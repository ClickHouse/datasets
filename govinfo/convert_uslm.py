#!/usr/bin/env python3
"""Turn USLM law XML into TSV: one row an enacted law.

    convert_uslm.py <source> <file-or-dir> [<skip-file>] > statutes.tsv

Two govinfo collections publish the same elements. STATUTE is the Statutes at Large, one XML
document a bound volume; PLAW is the slip laws of the current congresses, one document a
file. The metadata block is the same in both, and the same in volume 1 of 1789 as in volume
138 of 2024, which is why one parser reads 235 years of them.

A volume is not only public laws. It holds <pLaw> for the acts and resolutions and
<presidentialDoc> for the proclamations - 185 of them in volume 138 - and volumes 7 and 8 are
nothing but <presidentialDoc>, because those two volumes are the treaties: 262 treaties and
conventions from 1778 onward in volume 7, and 79 in volume 8. Reading only <pLaw> left those
two volumes empty and dropped every proclamation from the rest.

What differs with age is the vocabulary rather than the shape: an early law is a `Chapter`
numbered in Roman numerals, a modern one is a `Public Law` numbered in Arabic, so the number
is a string. `citableAs` appears twice on a modern law - once as "Public Law 118-35" and once
as "138 Stat. 3" - and the Stat. form is the one that is unambiguous across all of history.

<skip-file> is a list of `congress\\tlaw_type\\tlaw_number` already loaded, one a line. PLAW
overlaps the last published Statutes volume, and this is how the overlap is dropped rather
than duplicated; STATUTE is the authoritative printed text, so it wins.

Prints `rows=... skipped=...` to stderr at the end.
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

U = '{http://schemas.gpo.gov/xml/uslm}'
DC = '{http://purl.org/dc/elements/1.1/}'
STAT = re.compile(r'^(\d+)\s+Stat\.\s+(\d+)')


def esc(s):
    return (s.replace('\\', '\\\\').replace('\t', ' ')
             .replace('\n', '\\n').replace('\r', ''))


def squash(s):
    s = re.sub(r'[ \t]+', ' ', s)
    s = re.sub(r' *\n *', '\n', s)
    return re.sub(r'\n{3,}', '\n\n', s).strip()


def text_of(e):
    return squash(''.join(e.itertext())) if e is not None else ''


# "September 17, 1778" - how a date is written in the early volumes and on a proclamation.
MONTHS = {m: i + 1 for i, m in enumerate((
    'january', 'february', 'march', 'april', 'may', 'june', 'july', 'august',
    'september', 'october', 'november', 'december'))}
LONG_DATE = re.compile(r'^([A-Za-z]+)\s+(\d{1,2}),\s*(\d{4})$')


def as_date(s):
    s = s.strip()
    if re.match(r'^\d{4}-\d{2}-\d{2}$', s):
        return s
    m = LONG_DATE.match(s)
    if m and m.group(1).lower() in MONTHS:
        return '%s-%02d-%02d' % (m.group(3), MONTHS[m.group(1).lower()], int(m.group(2)))
    return '\\N'


def meta_of(law):
    """The meta block as a dict, keeping every value of a repeated key.

    The <preface> is read as a fallback for the fields meta leaves out. Over a thousand
    proclamations carry no `type` and no `title` in their meta and put both in the preface
    instead - the one that announces "A Proclamation" above the text - and reading only meta
    left them untyped and untitled.
    """
    out = {}
    for block in ('meta', 'preface'):
        b = law.find(U + block)
        if b is None:
            continue
        for c in b:
            k = c.tag.split('}')[-1]
            v = text_of(c)
            # The preface only fills a gap, and an empty <type/> in the meta is a gap: it is
            # there, it shadows nothing useful, and 19 proclamations a volume carry one.
            if block == 'preface' and any(x for x in out.get(k, [])):
                continue
            if block == 'preface' and k in out:
                out[k] = []
            out.setdefault(k, []).append(v)
    return out


def one(law, source, volume_hint, skip):
    """The row for one law, or None if it is not one."""
    m = meta_of(law)
    congress = (m.get('congress') or ['0'])[0]
    congress = congress if congress.isdigit() else '0'
    # The preface spells it as the printed page does - "A Proclamation" - and the meta as a
    # noun. Same thing; keep the noun.
    law_type = re.sub(r'^(An?|The)\s+', '', (m.get('type') or [''])[0]).strip()
    number = (m.get('docNumber') or [''])[0]
    if (congress, law_type, number) in skip:
        return None

    citation = stat_citation = ''
    for c in m.get('citableAs', []):
        if STAT.match(c):
            stat_citation = c
        elif not citation:
            citation = c
    # An early law cites itself only as a Stat. page, so the readable form is built from the
    # type and the number: "Chapter I". A modern one already carries "Public Law 118-35". A
    # treaty is numbered by nothing at all, so its Stat. page is the only name it has.
    if not citation:
        if law_type and number:
            citation = '%s %s' % (law_type, number)
        elif law_type and stat_citation:
            citation = '%s, %s' % (law_type, stat_citation)
    volume = page = '0'
    sm = STAT.match(stat_citation)
    if sm:
        volume, page = sm.group(1), sm.group(2)
    elif volume_hint:
        volume = volume_hint

    date = as_date((m.get('approvedDate') or m.get('date') or [''])[0])
    session = (m.get('session') or ['0'])[0]
    session = session if session.isdigit() else '0'

    # Everything but the metadata is the law as printed: the enacting clause, the sections,
    # and (on a modern one) the legislative history the Office of the Federal Register adds.
    body = squash('\n'.join(
        text_of(c) for c in law if c.tag != U + 'meta'))
    if not body:
        return None

    # A treaty has no <title> in its meta; the running head above the printed text is the
    # nearest thing to one, and it is what the volume's own table of contents uses.
    title = (m.get('title') or [''])[0]
    if not title:
        head = next((e for e in law.iter() if e.tag.split('}')[-1]
                     in ('centerRunningHead', 'heading', 'coverTitle')), None)
        title = text_of(head).split('\n')[0][:300]

    return [volume, page, congress, session, law_type, number,
            citation, stat_citation, date, title,
            (m.get('publicPrivate') or [''])[0], source, body]


def volume_of(root):
    """The Stat. volume from the volume-level meta, for a law that cites no Stat. page."""
    for m in root.iter(U + 'meta'):
        v = m.findtext(U + 'volume')
        if v and v.strip().isdigit():
            return v.strip()
    return ''


def is_fragment(row):
    """A continuation of the document before it, rather than a document.

    The digitisation splits some proclamations across several <presidentialDoc> elements. The
    first carries the metadata; the rest carry nothing at all - empty <title/>, <creator/>
    and <type/> in the preface and an empty meta - and pick the sentence up mid-paragraph.
    Nineteen a volume in the modern ones. Emitted as rows they would be text with no identity
    and the proclamations they came from would be truncated, so they go back on the end of
    the row before them.
    """
    return not row[4] and not row[5] and not row[7] and not row[9]


def do_file(path, source, skip, out):
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError:
        return 0, 1
    hint = volume_of(root)
    bad = 0
    if root.tag in (U + 'pLaw', U + 'presidentialDoc'):
        laws = [root]
    else:
        # Document order, so that a fragment follows the document it belongs to.
        laws = [e for e in root.iter() if e.tag in (U + 'pLaw', U + 'presidentialDoc')]
    rows = []
    for law in laws:
        row = one(law, source, hint, skip)
        if row is None:
            bad += 1
        elif is_fragment(row) and rows:
            rows[-1][12] = squash(rows[-1][12] + '\n' + row[12])
        elif is_fragment(row):
            bad += 1
        else:
            rows.append(row)
    for row in rows:
        out.write('\t'.join(
            [str(row[0]), str(row[1]), str(row[2]), str(row[3])]
            + [esc(x) for x in row[4:8]] + [row[8]]
            + [esc(x) for x in row[9:12]] + [esc(row[12])]) + '\n')
    return len(rows), bad


def main():
    source, path = sys.argv[1], sys.argv[2]
    skip = set()
    if len(sys.argv) > 3 and os.path.exists(sys.argv[3]):
        with open(sys.argv[3]) as f:
            for line in f:
                p = line.rstrip('\n').split('\t')
                if len(p) == 3:
                    skip.add(tuple(p))
    out = sys.stdout
    n = bad = 0
    files = [path] if os.path.isfile(path) else [
        os.path.join(path, f) for f in sorted(os.listdir(path)) if f.endswith('.xml')]
    for f in files:
        a, b = do_file(f, source, skip, out)
        n += a
        bad += b
    print('rows=%d skipped=%d' % (n, bad), file=sys.stderr)


if __name__ == '__main__':
    main()
