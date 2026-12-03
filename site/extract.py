#!/usr/bin/env python3
"""Read the repository and emit the website's metadata as TSV.

The site's content is the repository: a dataset's title and prose come out of its README.md,
its table list out of its .sql files, its cadence out of its update script's header, and its
example queries out of queries/*.sql. Nothing here is written by hand except site/tags.tsv, so
re-running this after a commit is all it takes to refresh the site.

  extract.py datasets  -> name, title, summary, readme, tags, tables, update_mode, schedule, licence
  extract.py queries   -> dataset, seq, file, title, note, sql
  extract.py tables    -> dataset, name, attach_sql
"""
import glob
import os
import re
import signal
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


DATASET_DIRS = {d for d in os.listdir(REPO)
                if os.path.isdir(os.path.join(REPO, d))
                and os.path.exists(os.path.join(REPO, d, 'README.md'))}


def site_links(text):
    """Point a README's sibling-dataset links at the website instead of the filesystem.

    A README is read in two places and they disagree about what `../bls/` means. On GitHub it is
    the sibling directory and it works; on the website the page lives at /dataset/<name>, so the
    browser resolves it to /bls/ and gets a 404. There were 253 of them across the collection,
    every one broken, and they are the most useful links in the text - the cross-references
    between datasets that explain how two of them relate.

    Rewritten only for names that really are datasets here, so a link to ../docs/ or anywhere
    else is left exactly as it was rather than pointed somewhere it is not.
    """
    def one(m):
        name, anchor = m.group(1), m.group(2) or ''
        if name not in DATASET_DIRS:
            return m.group(0)
        return '](/dataset/' + name + anchor + ')'
    text = re.sub(r'\]\(\.\./([A-Za-z0-9_]+)/?(?:README\.md)?(#[^)]*)?\)', one, text)
    # Anything still pointing out of the dataset's own directory is a file of this repository
    # that the website does not serve - four links into docs/. The link is unwrapped rather
    # than left to 404; each one's text already names the path, so nothing is lost by it.
    return re.sub(r'\[([^\]]*)\]\(\.\.?/[^)]*\)', r'\1', text)


def tsv(*fields):
    """TSV has no escape for a tab or a newline, so they are encoded the way ClickHouse reads them."""
    out = []
    for f in fields:
        s = str(f)
        out.append(s.replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n').replace('\r', ''))
    return '\t'.join(out)


def script_meta(path, key):
    try:
        with open(path) as fh:
            for line in fh:
                if line.startswith(f'# {key}:'):
                    return line.split(':', 1)[1].strip()
    except OSError:
        pass
    return ''


def read_tags():
    tags = {}
    try:
        for line in open(os.path.join(REPO, 'site', 'tags.tsv')):
            if line.startswith('#') or '\t' not in line:
                continue
            d, t = line.rstrip('\n').split('\t', 1)
            tags[d] = [x for x in t.split(',') if x]
    except OSError:
        pass
    return tags


def datasets():
    tags = read_tags()
    for d in sorted(os.listdir(REPO)):
        path = os.path.join(REPO, d)
        if not os.path.isdir(path) or d.startswith('.') or d not in tags:
            continue
        sqls = sorted(os.path.basename(f)[:-4] for f in glob.glob(f'{path}/*.sql'))
        if not sqls:
            continue
        readme = ''
        try:
            readme = open(os.path.join(path, 'README.md')).read()
        except OSError:
            pass
        title = ''
        for line in readme.split('\n'):
            if line.startswith('# '):
                title = line[2:].strip()
                break
        # The summary is the first prose paragraph after the heading - what the list page shows.
        #
        # A list marker is a dash or a star FOLLOWED BY SPACE. Testing the character alone threw
        # away any paragraph that opened in bold or italic and showed the next one instead, and
        # the next one is rarely an introduction: fourchan_pol's entry read "`thread` joins all
        # three. `no` is the post number", nflverse's "`epa` is expected points added" and
        # soccer's was two sentences about StatsBomb's license - a dataset it does not contain.
        body = readme.split('\n', 1)[1] if '\n' in readme else ''
        summary = ''
        for para in re.split(r'\n\s*\n', body):
            p = para.strip()
            if p and not p.startswith(('#', '|', '```', '>')) and not re.match(r'[-*]\s', p):
                summary = ' '.join(p.split())
                break
        up = os.path.join(path, 'update', 'run.sh')
        mode = script_meta(up, 'mode') if os.path.exists(up) else ''
        mode = mode if mode in ('cron', 'daemon') else 'static'
        license = ''
        for f in sorted(glob.glob(f'{path}/LICEN[CS]E*')):
            license = os.path.basename(f)
            break
        yield tsv(d, title, site_links(summary), site_links(readme),
                  '[' + ','.join(f"'{t}'" for t in tags[d]) + ']',
                  '[' + ','.join(f"'{t}'" for t in sqls) + ']',
                  mode, script_meta(up, 'schedule') if mode == 'cron' else '', license)


LIST_ITEM = re.compile(r'^\s*([-*+]|\d+[.)])\s+')


def join_para(lines):
    """One hard-wrapped paragraph back into one line - unless it is a list.

    A comment block is prose wrapped to the source's width, so the lines are joined with
    spaces. A list is the exception: its line breaks are the structure, and joining them
    turns six glossary entries into one run-on sentence. A wrapped continuation of an item
    is folded back onto the item it belongs to.
    """
    if not any(LIST_ITEM.match(l) for l in lines):
        return ' '.join(lines)
    out = []
    for l in lines:
        if LIST_ITEM.match(l) or not out:
            out.append(l.strip())
        else:
            out[-1] += ' ' + l.strip()
    return '\n'.join(out)


def queries():
    tags = read_tags()
    for d in sorted(tags):
        for f in sorted(glob.glob(os.path.join(REPO, d, 'queries', '*.sql'))):
            raw = open(f).read()
            # The leading comment block is the documentation, and it is a PARAGRAPH, hard-wrapped
            # to the source's line width. The title is therefore its first sentence, not its
            # first line: splitting on the newline cut titles mid-clause, and the page then drew
            # the two halves as separate blocks ("...the abstract never" / "mentions the
            # software..."). A sentence has to be long enough, and be followed by something that
            # starts a new one, so that an abbreviation or a decimal does not end the title.
            lines = raw.split('\n')
            head, i = [], 0
            while i < len(lines) and (lines[i].startswith('--') or not lines[i].strip()):
                if lines[i].startswith('--'):
                    head.append(lines[i][2:].strip())
                elif head:
                    break
                i += 1
            sql = '\n'.join(lines[i:]).strip()
            if not sql:
                continue
            base = os.path.basename(f)
            m = re.match(r'(\d+)', base)
            # Consecutive comment lines are one hard-wrapped paragraph; a bare `--` ends it.
            paras, cur = [], []
            for ln in head:
                if ln:
                    cur.append(ln)
                elif cur:
                    paras.append(cur)
                    cur = []
            if cur:
                paras.append(cur)

            first = join_para(paras[0]) if paras else ''
            split = re.match(r'(?s)(\S.{11,}?(?<![\s.][A-Za-z])[.!?])\s+(\S.*)', first)
            if split:
                title, rest = split.group(1), [split.group(2)]
                rest += [join_para(p) for p in paras[1:]]
            else:
                # Not prose: a bare label ("TPC-DS query 47"), or a SQL fragment quoted in the
                # comment. Fall back to the first line, and keep the rest's line breaks - the
                # fragment is only readable with them.
                title = paras[0][0] if paras else base
                rest = ['\n'.join(paras[0][1:])] + [join_para(p) for p in paras[1:]]
            note = '\n\n'.join(p for p in (x.strip() for x in rest) if p)
            yield tsv(d, int(m.group(1)) if m else 0, base, title, note, sql)


def tables():
    """The ATTACH statement a reader runs, with the public disk inlined.

    This repeats what lib/publish.sh does to each .sql file - rewrite the database name and
    replace `disk = 'datasets'` with the anonymous read-only disk for that dataset's prefix -
    because the site has to show exactly what the published database contains.
    """
    base = os.environ.get('R2_PUBLIC_URL', 'https://data.clickhouse.com/public-datasets')
    tags = read_tags()
    for d in sorted(tags):
        for f in sorted(glob.glob(os.path.join(REPO, d, '*.sql'))):
            name = os.path.basename(f)[:-4]
            sql = open(f).read()
            disk = ("disk(type = 's3_plain_rewritable', endpoint = '%s/data/%s/', "
                    "no_sign_request = true, readonly = true)" % (base, d))
            sql = sql.replace("disk = 'datasets'", 'disk = ' + disk)
            # Keep only the statement; the leading comments are already shown as documentation.
            lines = [l for l in sql.split('\n')]
            while lines and (lines[0].startswith('--') or not lines[0].strip()):
                lines.pop(0)
            yield tsv(d, name, '\n'.join(lines).strip())


if __name__ == '__main__':
    # Die quietly when the reader goes away rather than raising BrokenPipeError, which under
    # `set -o pipefail` takes the loader down with exit 141.
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    what = sys.argv[1] if len(sys.argv) > 1 else 'datasets'
    gen = {'datasets': datasets, 'queries': queries, 'tables': tables}[what]
    for row in gen():
        print(row)
