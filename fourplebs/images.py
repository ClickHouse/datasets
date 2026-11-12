#!/usr/bin/env python3
"""One 4plebs image tarball -> RowBinary rows of fourplebs_images on stdout.

    images.py <board> <path to tar.gz>

RowBinary rather than TSV because the payload is a JPEG: every escaping scheme that is safe for
binary costs more than the length prefix it replaces, and TabSeparated would have to escape
roughly one byte in sixty-four of thirty-two terabytes. A RowBinary String is a varint length
and then the bytes, which is what the column already is.

The tar is read in streaming mode (`r|gz`), so a forty-seven gigabyte member list never exists
in memory and the file is decompressed once, in order. Directories and 4plebs' occasional
zero-length placeholder are skipped; the member name carries the directory the archive groups by
and only its basename is the join key.

Counts go to stderr, because stdout is the insert.
"""

import os
import sys
import tarfile


def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | 0x80 if n else b)
        if not n:
            return bytes(out)


def s(b):
    return varint(len(b)) + b


def main():
    board = sys.argv[1].encode()
    path = sys.argv[2]
    out = sys.stdout.buffer
    n = 0
    skipped = 0
    with tarfile.open(path, mode='r|gz') as tf:
        for m in tf:
            if not m.isfile():
                continue
            name = os.path.basename(m.name)
            if not name or m.size == 0:
                skipped += 1
                continue
            f = tf.extractfile(m)
            if f is None:
                skipped += 1
                continue
            data = f.read()
            # The tar header's size is what the archive claims; what was read is what there is.
            # They disagree only on a truncated member, and then the bytes win.
            out.write(s(board) + s(name.encode()) +
                      len(data).to_bytes(4, 'little') + s(data))
            n += 1
    out.flush()
    print('%s: %d images, %d skipped' % (os.path.basename(path), n, skipped), file=sys.stderr)


if __name__ == '__main__':
    main()
