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
        body = readme.split('\n', 1)[1] if '\n' in readme else ''
        summary = ''
        for para in re.split(r'\n\s*\n', body):
            p = para.strip()
            if p and not p.startswith(('#', '-', '|', '*', '```', '>')):
                summary = ' '.join(p.split())
                break
        up = os.path.join(path, 'update', 'run.sh')
        mode = script_meta(up, 'mode') if os.path.exists(up) else ''
        mode = mode if mode in ('cron', 'daemon') else 'static'
        licence = ''
        for f in sorted(glob.glob(f'{path}/LICEN[CS]E*')):
            licence = os.path.basename(f)
            break
        yield tsv(d, title, summary, readme, '[' + ','.join(f"'{t}'" for t in tags[d]) + ']',
                  '[' + ','.join(f"'{t}'" for t in sqls) + ']',
                  mode, script_meta(up, 'schedule') if mode == 'cron' else '', licence)


def queries():
    tags = read_tags()
    for d in sorted(tags):
        for f in sorted(glob.glob(os.path.join(REPO, d, 'queries', '*.sql'))):
            raw = open(f).read()
            # The leading comment block is documentation; the first line of it is the title.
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
            yield tsv(d, int(m.group(1)) if m else 0, base,
                      head[0] if head else base, '\n'.join(head[1:]).strip(), sql)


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
