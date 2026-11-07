#!/usr/bin/env python3
"""The SEC's CIK-to-name lookup, from its flat file on stdin to TSV on stdout.

    cik_lookup.py < cik-lookup-data.txt > filers.tsv

The format is `NAME:CIK:` with a trailing colon, one line a name. A name may itself contain a
colon - "SMITH, JOHN: TRUSTEE" and similar - so the split is anchored on the last two fields
rather than on the first.

A few thousand lines have an empty name: CIKs the SEC has kept the number for and dropped the
registrant of. They are emitted as they are, because dropping them would make the table
disagree with the source about how many CIKs exist.

Prints `names=... ciks=... unparsed=...` to stderr.
"""
import re, sys

LINE = re.compile(r'^(.*):(\d{1,10}):\s*$')


def main():
    n = unparsed = 0
    ciks = set()
    out = sys.stdout
    for line in sys.stdin:
        m = LINE.match(line.rstrip('\n'))
        if not m:
            if line.strip():
                unparsed += 1
            continue
        cik = int(m.group(2))
        name = m.group(1).replace('\\', '\\\\').replace('\t', ' ')
        out.write('%d\t%s\n' % (cik, name))
        ciks.add(cik)
        n += 1
    out.flush()
    print('names=%d ciks=%d unparsed=%d' % (n, len(ciks), unparsed), file=sys.stderr)


if __name__ == '__main__':
    main()
