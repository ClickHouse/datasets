#!/usr/bin/env python3
"""Lists every data file of AEMO's monthly MMSDM archive, whichever way that month is published.

    inventory.py [<first YYYY_MM> [<last YYYY_MM>]] > files.tsv

Since 2015 a month is a directory of zips. Before that it is one big zip of zips, whose central
directory is read with an HTTP range request, so nothing has to be downloaded to know what is in it.

Output, tab separated: month, folder (DATA, P5MIN_ALL_DATA, PREDISP_ALL_DATA), source table name as the
file spells it, file name, bytes, url, offset, method, compressed size. For a file of its own offset is
-1; for a member of a monthly zip, offset is that of its local header.
"""
import concurrent.futures as cf, re, struct, sys, time, urllib.parse, urllib.request

HOST = 'https://nemweb.com.au'
ROOT = '/Data_Archive/Wholesale_Electricity/MMSDM/'
UA = 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/ClickHouse)'
FOLDERS = ('DATA', 'P5MIN_ALL_DATA', 'PREDISP_ALL_DATA')


def get(url, rng=None):
    time.sleep(1)
    for attempt in range(8):
        try:
            h = {'User-Agent': UA}
            if rng: h['Range'] = f'bytes={rng}'
            with urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=120) as r:
                if rng and r.status != 206: raise IOError(f'range ignored: {url}')
                return r.read(), r.headers
        except urllib.error.HTTPError as e:
            if e.code == 404: return None, None
            err = e
        except Exception as e:
            err = e
        time.sleep(min(300, 5 * 2 ** attempt))
    raise err


def listing(path):
    b, _ = get(HOST + path)
    if b is None: return None
    return [(u, None if s.startswith('&') else int(s)) for s, u in
            re.findall(r'[AP]M\s+(\d+|&lt;dir&gt;)\s+<A HREF="([^"]+)"', b.decode('utf8', 'replace'), re.I)]


def table_of(name):
    """PUBLIC_DVD_X_200907010000.zip, PUBLIC_ARCHIVE#X#ALL#FILE01#202408010000.zip -> X, X"""
    n = urllib.parse.unquote(name)
    m = re.match(r'PUBLIC_(?:DVD|ARCHIVE)[_#](.+?)(?:#ALL)?(?:[#_]FILE\d+)?[_#]\d{6,14}\.zip$', n, re.I)
    return m.group(1).upper() if m else None


def central_directory(url):
    tail, h = get(url, '-4000000')
    total = int(h['Content-Range'].rsplit('/', 1)[1])
    base = total - len(tail)
    e = tail.rfind(b'PK\x05\x06')
    n, size, off = struct.unpack('<HII', tail[e + 10:e + 20])
    if 0xffffffff in (size, off) or n == 0xffff:
        e64 = tail.rfind(b'PK\x06\x06')
        n, size, off = struct.unpack('<QQQ', tail[e64 + 32:e64 + 56])
    cd = tail[off - base:] if off >= base else get(url, f'{off}-{off + size - 1}')[0]
    i, out = 0, []
    for _ in range(n):
        assert cd[i:i + 4] == b'PK\x01\x02'
        method, = struct.unpack('<H', cd[i + 10:i + 12])
        csize, usize, nl, xl, cl = struct.unpack('<IIHHH', cd[i + 20:i + 34])
        loc, = struct.unpack('<I', cd[i + 42:i + 46])
        name = cd[i + 46:i + 46 + nl].decode('latin1')
        x, j = cd[i + 46 + nl:i + 46 + nl + xl], 0
        while j + 4 <= len(x):
            t, l = struct.unpack('<HH', x[j:j + 4])
            if t == 1:
                v = list(struct.unpack(f'<{l // 8}Q', x[j + 4:j + 4 + l // 8 * 8]))
                if usize == 0xffffffff: usize = v.pop(0)
                if csize == 0xffffffff: csize = v.pop(0)
                if loc == 0xffffffff: loc = v.pop(0)
            j += 4 + l
        out.append((name, method, csize, usize, loc))
        i += 46 + nl + xl + cl
    return out


def month(ym):
    y = ym[:4]
    rows, other = [], []
    base = f'{ROOT}{y}/MMSDM_{ym}/MMSDM_Historical_Data_SQLLoader/'
    if int(y) >= 2015:
        for f in FOLDERS:
            for u, s in listing(base + f + '/') or []:
                n = u.rsplit('/', 1)[1]
                if s is None: continue
                t = table_of(n)
                (rows if t else other).append((ym, f, t or '?', urllib.parse.unquote(n), s, HOST + u, -1, 0, s))
    else:
        url = f'{HOST}{ROOT}{y}/MMSDM_{ym}.zip'
        for name, method, c, u, off in central_directory(url):
            p = name.replace('\\', '/').split('/')
            if name.endswith('/') or p[-2:-1] and p[-2].upper() in ('CTL', 'BCP_FMT', 'BCP_DATA', 'UTILITIES', 'DOCUMENTATION', 'LOGS'): continue
            t = table_of(p[-1])
            f = p[-2].upper() if len(p) > 1 else ''
            (rows if t and f in FOLDERS else other).append((ym, f, t or '?', p[-1], u, url, off, method, c))
    return ym, rows, other


def main():
    a = sys.argv[1] if len(sys.argv) > 1 else '2009_07'
    z = sys.argv[2] if len(sys.argv) > 2 else time.strftime('%Y_%m')
    months = [f'{y}_{m:02}' for y in range(2009, 2100) for m in range(1, 13) if a <= f'{y}_{m:02}' <= z]
    with cf.ThreadPoolExecutor(int(__import__('os').environ.get('AEMO_LIST_JOBS', 2))) as ex:
        for ym, rows, other in ex.map(month, months):
            print(f'{ym}: {len(rows)} files, {sum(r[8] for r in rows) / 1e9:.2f} GB, {len(other)} others', file=sys.stderr)
            for r in rows: print(*r, sep='\t')
            for r in other: print('  other', r[1], r[3], r[4], file=sys.stderr)


main()
