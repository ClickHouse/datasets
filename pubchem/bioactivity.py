#!/usr/bin/env python3
"""One PubChem Concise bioactivity zip -> TSV of (aid, sid, cid, outcome, score) on stdout.

    bioactivity.py <zip>

The shape of this source is the whole reason for a script. Each zip holds a thousand members,
one per assay, and each member is *itself* gzipped - `0100001_0101000/100001.concise.csv.gz`.
`unzip -p` over the whole archive produces a valid multi-member gzip stream that zcat will
happily decompress in one go, which looks like the answer and is not: **the assay id is in the
member's name and nowhere in its rows**, so a concatenation loses which experiment every
measurement belongs to. The member has to be opened one at a time.

Each CSV carries a header and then two pseudo-rows, RESULT_TYPE and RESULT_DESCR, which
describe the depositor's own extra columns rather than measuring anything. They are dropped by
requiring the first field to be a number: PUBCHEM_RESULT_TAG is a row counter within the assay.

Only the five columns every assay has are kept. The depositor's own result columns - an IC50
here, a percent inhibition there - differ in name, unit and meaning between assays, and
flattening them into one table would invite exactly the comparison they do not support. They
stay in PubChem.
"""

import csv
import gzip
import io
import re
import sys
import zipfile

MEMBER = re.compile(r'(?:^|/)(\d+)\.concise\.csv\.gz$')


def tsv(s):
    return s.replace('\\', '\\\\').replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')


def main():
    out = sys.stdout
    with zipfile.ZipFile(sys.argv[1]) as zf:
        for info in zf.infolist():
            m = MEMBER.search(info.filename)
            if not m:
                continue
            aid = m.group(1)
            try:
                with zf.open(info) as raw, gzip.open(raw, 'rt', encoding='utf-8',
                                                     errors='replace') as fh:
                    reader = csv.reader(fh)
                    header = next(reader, None)
                    if not header:
                        continue
                    idx = {name: i for i, name in enumerate(header)}
                    i_sid = idx.get('PUBCHEM_SID')
                    i_cid = idx.get('PUBCHEM_CID')
                    i_out = idx.get('PUBCHEM_ACTIVITY_OUTCOME')
                    i_scr = idx.get('PUBCHEM_ACTIVITY_SCORE')
                    if i_sid is None:
                        continue
                    for row in reader:
                        if not row or not row[0].isdigit():
                            continue          # RESULT_TYPE, RESULT_DESCR and any blank line
                        def get(i):
                            return row[i].strip() if i is not None and i < len(row) else ''
                        sid = get(i_sid)
                        if not sid.isdigit():
                            continue
                        cid = get(i_cid)
                        score = get(i_scr)
                        out.write('\t'.join((
                            aid, sid,
                            cid if cid.isdigit() else '0',
                            tsv(get(i_out)),
                            score if score.isdigit() else '\\N')) + '\n')
            except (zipfile.BadZipFile, gzip.BadGzipFile, EOFError, OSError) as e:
                print('%s: %s: %s' % (sys.argv[1], info.filename, e), file=sys.stderr)


if __name__ == '__main__':
    main()
