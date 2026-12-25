#!/usr/bin/env python3
"""Headers and key checks of sample files, for writing the table definitions.

    peek.py headers files.tsv  > headers.tsv     the I line of the first and the last file of every table
"""
import concurrent.futures as cf, struct, sys, time, urllib.request, zlib
UA = 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/ClickHouse)'


def rng(url, a, b):
    for i in range(8):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': UA, 'Range': f'bytes={a}-{b}'}), timeout=60) as r:
                return r.read()
        except Exception as e:
            err = e; time.sleep(min(300, 5 * 2 ** i))
    raise err


def member(b):
    """the first bytes of the first member of a zip, from the first bytes of the zip"""
    method, = struct.unpack('<H', b[8:10]); nl, xl = struct.unpack('<HH', b[26:30])
    d = b[30 + nl + xl:]
    return zlib.decompressobj(-15).decompress(d) if method == 8 else d


def head(p):
    off = int(p[6]); a = max(off, 0)
    b = rng(p[5], a, a + 16383)
    if off >= 0: b = member(b)
    t = member(b).decode('latin1').split('\n')
    return next((x.strip() for x in t if x.startswith('I,')), 'NONE ' + t[0][:80])


if __name__ == '__main__':
    rows = [l.rstrip('\n').split('\t') for l in open(sys.argv[2])]
    span = {}
    for p in sorted(rows):
        span.setdefault((p[1], p[2]), [p, p])[1] = p
    todo = list({tuple(x) for v in span.values() for x in v})
    todo.sort()
    print(len(todo), file=sys.stderr)
    with cf.ThreadPoolExecutor(1) as ex:
        for p, h in zip(todo, ex.map(head, todo)): print(p[0], p[1], p[2], h, sep='\t', flush=True)
