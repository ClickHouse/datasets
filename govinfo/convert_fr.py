#!/usr/bin/env python3
"""Turn a directory of Federal Register XML into TSV: one row a document.

    convert_fr.py <dir> [<skip-file>] > fr.tsv

One file is one day's issue, and an issue holds rules, proposed rules, notices, presidential
documents and the occasional correction. The document elements nest - NEWPART wraps a NOTICES
that wraps the NOTICE, and PRESDOC wraps PRESDOCU - so this walks the whole tree for the five
document tags rather than reading the top level.

The document's own metadata is in its PREAMB: the agency, the CFR parts it touches, the
regulation identifier number, the subject, the one-line action and the summary. The FR
document number, which is how the Federal Register cites itself and how regulations.gov
refers back to it, is in the FRDOC trailer as "[FR Doc. 2024-31204 Filed 12-31-24; 8:45 am]".

The printed page range comes from the PRTPAGE markers inside the document. Pagination runs
continuously through a volume - a year - so the first page is also an ordering within the year.

<skip-file> is a list of document keys already loaded, one a line - the FR document number
where there is one, and `date:page_start:page_end` where there is not. The current month's
zip grows with every issue, so an update re-fetches it and appends only what is new.

Prints `rows=... skipped=...` to stderr at the end.
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

DOC_TYPES = {
    'RULE': 'rule',
    'PRORULE': 'proposed_rule',
    'NOTICE': 'notice',
    'PRESDOCU': 'presidential',
    'CORRECT': 'correction',
}

# A presidential document has none of the agency apparatus - no AGENCY, no RIN, no SUBJECT -
# and instead carries its kind as the element inside PRESDOCU, its citation in PROC or
# EXECORDR ("Executive Order 14133 of December 30, 2024") and its title in HD.
PRES_KINDS = {
    'EXECORD': ('executive_order', 'EXECORDR'),
    'PROCLA': ('proclamation', 'PROC'),
    'PRMEMO': ('presidential_memorandum', 'PRMEMO'),
    'PRNOTICE': ('presidential_notice', 'PRNOTICE'),
    'PRORDER': ('presidential_order', 'PRORDER'),
    'DETERM': ('presidential_determination', 'DETERM'),
}
PRESIDENT = 'EXECUTIVE OFFICE OF THE PRESIDENT' 
FRDOC = re.compile(r'FR Doc\.?\s+([0-9A-Za-z-]+)')
FNAME = re.compile(r'^FR-(\d{4}-\d{2}-\d{2})\.xml$')


def esc(s):
    return (s.replace('\\', '\\\\').replace('\t', ' ')
             .replace('\n', '\\n').replace('\r', ''))


def arr(items):
    return '[' + ','.join("'" + i.replace('\\', '\\\\').replace("'", "\\'") + "'"
                          for i in items) + ']'


def squash(s):
    s = re.sub(r'[ \t]+', ' ', s)
    s = re.sub(r' *\n *', '\n', s)
    return re.sub(r'\n{3,}', '\n\n', s).strip()


def text_of(e):
    return squash(''.join(e.itertext())) if e is not None else ''


def all_text(doc, tag):
    out = []
    pre = doc.find('PREAMB')
    for e in (pre if pre is not None else doc).findall(tag):
        t = text_of(e)
        if t:
            out.append(t)
    return out


def label_strip(s, label):
    """PREAMB fields repeat their own label: "ACTION: Final rule." -> "Final rule."."""
    s = s.strip()
    if s.upper().startswith(label):
        s = s[len(label):].lstrip(': \t')
    return s.strip()


def doc_key(frdoc, date, page_start, page_end):
    """What identifies a document across re-fetches of its month."""
    return frdoc or '%s:%s:%s' % (date, page_start, page_end)


def main():
    d = sys.argv[1]
    skip = set()
    if len(sys.argv) > 2 and os.path.exists(sys.argv[2]):
        with open(sys.argv[2]) as f:
            skip = {line.strip() for line in f if line.strip()}
    out = sys.stdout
    n = skipped = 0
    for fn in sorted(os.listdir(d)):
        m = FNAME.match(fn)
        if not m:
            continue
        date = m.group(1)
        try:
            root = ET.parse(os.path.join(d, fn)).getroot()
        except ET.ParseError:
            skipped += 1
            continue
        vol = (root.findtext('VOL') or '0').strip() or '0'
        issue = (root.findtext('NO') or '0').strip() or '0'
        if not vol.isdigit():
            vol = '0'
        if not issue.isdigit():
            issue = '0'

        for tag, kind in DOC_TYPES.items():
            for doc in root.iter(tag):
                # Pagination is continuous within a volume and a volume has never run past
                # about 110,000 pages, so a larger PRTPAGE is a typo in the source rather
                # than a page. One exists: a 2011 notice of the Committee for Purchase from
                # People Who Are Blind or Severely Disabled starts on page 53,419 and claims
                # to end on 534,183, which would make it the longest document ever printed.
                pages = [p.get('P') for p in doc.iter('PRTPAGE') if (p.get('P') or '').isdigit()]
                pages = sorted(p for p in (int(x) for x in pages) if p <= 200000)
                frdoc = ''
                # A rule keeps FRDOC as a direct child; a presidential document buries it
                # one level down, inside the EXECORD or PROCLA.
                fr = next(doc.iter('FRDOC'), None)
                if fr is not None:
                    mm = FRDOC.search(text_of(fr))
                    if mm:
                        frdoc = mm.group(1)

                pre = doc.find('PREAMB')
                agency = text_of(pre.find('AGENCY')) if pre is not None else ''
                subtype = citation = ''
                subject = ' '.join(all_text(doc, 'SUBJECT'))
                if kind == 'presidential':
                    agency = agency or PRESIDENT
                    for child in doc:
                        if child.tag in PRES_KINDS:
                            subtype, cite_tag = PRES_KINDS[child.tag]
                            citation = text_of(next(child.iter(cite_tag), None))
                            subject = subject or text_of(next(child.iter('HD'), None))
                            break
                p0 = str(pages[0]) if pages else '0'
                p1 = str(pages[-1]) if pages else '0'
                if doc_key(frdoc, date, p0, p1) in skip:
                    skipped += 1
                    continue
                body = text_of(doc)
                if not body:
                    skipped += 1
                    continue

                out.write('\t'.join((
                    date, vol, issue, kind, esc(subtype), esc(citation),
                    esc(frdoc), esc(agency),
                    arr(all_text(doc, 'SUBAGY')),
                    arr(all_text(doc, 'CFR')),
                    arr(label_strip(x, 'RIN') for x in all_text(doc, 'RIN')),
                    esc(subject),
                    esc(label_strip(' '.join(all_text(doc, 'ACT')), 'ACTION')),
                    esc(label_strip(' '.join(all_text(doc, 'SUM')), 'SUMMARY')),
                    esc(label_strip(' '.join(all_text(doc, 'EFFDATE') + all_text(doc, 'DATES')),
                                    'DATES')),
                    p0, p1,
                    esc(text_of(doc.find('BILCOD'))),
                    esc(body),
                )) + '\n')
                n += 1
    print('rows=%d skipped=%d' % (n, skipped), file=sys.stderr)


if __name__ == '__main__':
    main()
