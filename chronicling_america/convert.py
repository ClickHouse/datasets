#!/usr/bin/env python3
"""One batch of Chronicling America OCR, from a tar stream on stdin to TSV on stdout.

    lbzip2 -dc ak_albatross_ver01.tar.bz2 | convert.py ak_albatross_ver01 > pages.tsv

The archive stores a page as two files under a path that is itself the metadata:

    sn86092276/1909/07/01/ed-1/seq-4/ocr.txt     the OCR text
    sn86092276/1909/07/01/ed-1/seq-4/ocr.xml     ALTO, with a box round every word

Only the text is loaded. The ALTO is 97% of the bytes - 833 MB of the 857 MB in the batch
this was written against - and word coordinates are of no use without the page images, which
are not published here at all.

The tar is read as a stream rather than opened as a file, because the input is a pipe: lbzip2
does the decompression across every core, where Python's own bz2 module would do it on one at
the 7.7 MB/s that makes a 2.7 TB archive a four-day job instead of a four-hour one. The cost
is that the ALTO bytes still flow through this process to be discarded, which is cheap.

Prints `pages=... bytes=... skipped=...` to stderr at the end.
"""
import os, re, sys, tarfile

# sn86092276/1909/07/01/ed-1/seq-4/ocr.txt
PATH = re.compile(r'^([^/]+)/(\d{4})/(\d{2})/(\d{2})/ed-(\d+)/seq-(\d+)/ocr\.txt$')


def esc(s):
    return (s.replace('\\', '\\\\').replace('\t', '\\t')
             .replace('\n', '\\n').replace('\r', '\\r'))


def main(batch):
    out = sys.stdout
    n = nbytes = skipped = 0
    tar = tarfile.open(fileobj=sys.stdin.buffer, mode='r|')
    for member in tar:
        if not member.isfile():
            continue
        m = PATH.match(member.name)
        if not m:
            # Everything that is not a page of text: the ALTO, and the occasional stray.
            if not member.name.endswith('.xml'):
                skipped += 1
            continue
        lccn, year, month, day, edition, seq = m.groups()
        f = tar.extractfile(member)
        if f is None:
            continue
        raw = f.read()
        nbytes += len(raw)
        # The OCR is whatever the scanning contractor produced; a few batches are not UTF-8.
        text = raw.decode('utf-8', 'replace')
        out.write('\t'.join([
            lccn, '%s-%s-%s' % (year, month, day), edition, seq, batch, esc(text),
        ]))
        out.write('\n')
        n += 1
    out.flush()
    print('pages=%d bytes=%d skipped=%d' % (n, nbytes, skipped), file=sys.stderr)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
