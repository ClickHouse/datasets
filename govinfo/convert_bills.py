#!/usr/bin/env python3
"""Turn a directory of BILLS XML into TSV: one row a bill version.

    convert_bills.py <dir> [<skip-file>] > bill_text.tsv

govinfo publishes every *version* of every bill, not just the final one, so a bill that moved
through the House and the Senate is here several times over - introduced, reported, engrossed,
enrolled. The version is the last letters of the file name:

    BILLS-119hr23ih.xml    119th Congress, H.R. 23, Introduced in House

The number separates the type from the version, which is why one regular expression can take
the file name apart. A version can carry a digit (BILLS-119hr3426rfs2.xml is the second
reprint of a referred-in-Senate text), so the version is letters followed by anything.

Three root elements appear: <bill>, <resolution> and <amendment-doc>. They differ in the
attribute that names the stage and in the element that holds the body, and in nothing else
this cares about.

<skip-file> is a list of package ids already loaded, one a line. The zip for a session that
is still sitting grows as bills are introduced, so an update re-fetches it; a version is an
immutable document once published, so appending what is new is right and re-inserting what is
there is not.

Prints `rows=... skipped=...` to stderr at the end.
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

DC = '{http://purl.org/dc/elements/1.1/}'
NAME = re.compile(r'^BILLS-(\d{2,3})([a-z]+)(\d+)([a-z][a-z0-9]*)\.xml$')


def esc(s):
    return (s.replace('\\', '\\\\').replace('\t', ' ')
             .replace('\n', '\\n').replace('\r', ''))


def squash(s):
    s = re.sub(r'[ \t]+', ' ', s)
    s = re.sub(r' *\n *', '\n', s)
    return re.sub(r'\n{3,}', '\n\n', s).strip()


# The bill DTD marks structure with elements and no whitespace, so joining itertext() runs the
# pieces together: <enum>1.</enum><header>Short title</header><text>This Act...</text> comes
# out as "1.Short titleThis Act". These are the elements that start a new line, and the two
# that are a line's prefix and its heading.
BLOCK = frozenset((
    'section', 'subsection', 'paragraph', 'subparagraph', 'clause', 'subclause', 'item',
    'subitem', 'text', 'quoted-block', 'after-quoted-block', 'continuation-text', 'amend',
    'toc-entry', 'attestation', 'endorsement', 'proviso', 'appropriations-major',
    'appropriations-intermediate', 'appropriations-small', 'official-title', 'legis-type',
))


def _walk(e, out):
    if e.tag in BLOCK:
        out.append('\n')
    if e.text:
        out.append(e.text)
    for c in e:
        _walk(c, out)
    if e.tag == 'enum':
        out.append(' ')
    elif e.tag == 'header':
        out.append('\n')
    if e.tail:
        out.append(e.tail)


def text_of(e):
    if e is None:
        return ''
    out = []
    _walk(e, out)
    return squash(''.join(out))


def first(root, *paths):
    for p in paths:
        e = root.find(p)
        if e is not None:
            t = text_of(e)
            if t:
                return t
    return ''


def main():
    d = sys.argv[1]
    skip = set()
    if len(sys.argv) > 2 and os.path.exists(sys.argv[2]):
        with open(sys.argv[2]) as f:
            skip = {line.strip() for line in f if line.strip()}
    out = sys.stdout
    n = skipped = 0
    for fn in sorted(os.listdir(d)):
        m = NAME.match(fn)
        if not m:
            skipped += 1
            continue
        if fn[:-4] in skip:
            skipped += 1
            continue
        congress, btype, number, version = m.groups()
        try:
            root = ET.parse(os.path.join(d, fn)).getroot()
        except ET.ParseError:
            skipped += 1
            continue

        stage = (root.get('bill-stage') or root.get('resolution-stage')
                 or root.get('amendment-stage') or '')
        # dc:date is the date of this version, not of the bill. An enrolled text carries the
        # date it was enrolled, which is what makes the version history a timeline.
        # 5.7% of versions carry an empty <dc:date> - mostly engrossed texts, which have no
        # action block in the masthead either. The element is there and is empty at the
        # source, so the column is Nullable rather than quietly 1970.
        date = first(root, 'metadata/dublinCore/%sdate' % DC)
        date = date[:10] if re.match(r'^\d{4}-\d{2}-\d{2}', date) else '\\N'

        title = first(root, 'metadata/dublinCore/%stitle' % DC)
        official = first(root, 'form/official-title')
        legis_num = first(root, 'form/legis-num')
        chamber = first(root, 'form/current-chamber')

        # Everything that is not the metadata or the masthead is the text of the measure.
        body = []
        for child in root:
            if child.tag in ('metadata', 'form'):
                continue
            body.append(text_of(child))
        body = squash('\n'.join(x for x in body if x))
        if not body:
            skipped += 1
            continue

        out.write('\t'.join((
            fn[:-4], congress, btype, number, version, esc(stage), date,
            esc(title), esc(official), esc(legis_num), esc(chamber), esc(body),
        )) + '\n')
        n += 1
    print('rows=%d skipped=%d' % (n, skipped), file=sys.stderr)


if __name__ == '__main__':
    main()
