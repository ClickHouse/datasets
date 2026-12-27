#!/usr/bin/env python3
"""Reads files of AEMO's monthly archive and writes their rows to stdout as ClickHouse Native.

    load.py <batch.tsv> <structure.tsv> <work dir> <ledger out.tsv>   > rows.native

batch.tsv      lines of tools/inventory.py, all of one table
structure.tsv  the table's columns: name, type, whether it is in the key (from system.columns), in order

For every file: download it (a file of its own, or one member of a monthly zip by HTTP range), read the
header, refuse it if it has a column the table lacks, convert, and compare the number of rows with the
file's own trailer. The ledger lines are written only for files that passed all of it. Any failure is
exit 1, or exit 75 if the site refused us, which means: stop, do not go on to the next batch.

The layout of a file:
    C,SETP.WORLD,DVD_DISPATCHLOAD,AEMO,PUBLIC,...        comment
    I,DISPATCH,UNIT_SOLUTION,6,SETTLEMENTDATE,RUNNO,...  header
    D,DISPATCH,UNIT_SOLUTION,6,"2026/11/01 00:05:00",... rows
    C,"END OF REPORT",4985571                            the number of lines, all of them
"""
import fcntl, json, os, re, struct, subprocess, sys, tempfile, time, urllib.error, urllib.request, zipfile

UA = 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/ClickHouse)'
CHUNK = 64 << 20
REFUSED = 75
LATE_KEYS = {'DIRECTION', 'STUDYREGIONID', 'INTERVENTION', 'PASAAVAILABILITY'}


def log(*a):
    print(time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()), '[aemo_nem]', *a, file=sys.stderr, flush=True)


def pace():
    """All workers together start at most one request every AEMO_PACE seconds: the site refuses by the number of
    requests, not by their size, and the archive has thirty thousand files, most of them tiny."""
    f = os.environ.get('AEMO_PACE_FILE')
    if not f: return
    with open(f, 'a+') as h:
        fcntl.flock(h, fcntl.LOCK_EX)
        h.seek(0)
        wait = float(h.read() or 0) + float(os.environ.get('AEMO_PACE', '1')) - time.time()
        if 0 < wait < 60: time.sleep(wait)
        h.truncate(0)
        h.write(str(time.time()))


def fetch_range(url, first, last, out):
    """Appends bytes first..last of url to the open file, resuming after a broken connection."""
    pos, tries, refusals = first, 0, 0
    while pos <= last:
        try:
            end = min(last, pos + CHUNK - 1)
            pace()
            req = urllib.request.Request(url, headers={'User-Agent': UA, 'Range': f'bytes={pos}-{end}'})
            with urllib.request.urlopen(req, timeout=120) as r:
                if r.status != 206: raise IOError(f'status {r.status} for a range request')
                while b := r.read(1 << 20):
                    out.write(b)
                    pos += len(b)
            tries = 0
        except urllib.error.HTTPError as e:
            # "403 Website is unavailable" is how the site says it has had enough of us (seen with 16
            # connections open). Wait long, and give up on the whole run rather than hammer it.
            if e.code in (403, 429, 503):
                refusals += 1
                log(f'refused ({e.code}), waiting {60 * 2 ** refusals} s: {url}')
                if refusals > 4:
                    log(f'refused {refusals} times ({e.code}): {url}')
                    sys.exit(REFUSED)
                time.sleep(60 * 2 ** refusals)
            else:
                tries += 1
                if tries > 6: raise
                time.sleep(5 * 2 ** tries)
        except Exception as e:
            tries += 1
            if tries > 8: raise
            log(f'retrying at byte {pos}: {e}')
            time.sleep(5 * 2 ** min(tries, 6))


def download(row, dest):
    size, url, offset, method, csize = int(row[4]), row[5], int(row[6]), int(row[7]), int(row[8])
    with open(dest, 'wb') as f:
        if offset < 0:
            fetch_range(url, 0, size - 1, f)
        else:
            # One request: the local header is 30 bytes, the name and an extra field of unknown length,
            # so a little more than needed is read, and cut below. The central directory follows the
            # last member, so there is always something to read.
            fetch_range(url, offset, offset + 30 + csize + 1023, f)
    if offset >= 0:
        with open(dest, 'rb') as i, open(dest + '.y', 'wb') as o:
            lh = i.read(30)
            if lh[:4] != b'PK\x03\x04': raise IOError(f'no zip member at {offset} of {url}')
            nl, xl = struct.unpack('<HH', lh[26:30])
            if nl + xl > 1024: raise IOError(f'{row[3]}: a local header of {nl + xl} bytes')
            i.seek(nl + xl, 1)
            left = csize
            while left:
                b = i.read(min(left, 1 << 20))
                if not b: raise IOError(f'{row[3]}: short read')
                o.write(b); left -= len(b)
        os.replace(dest + '.y', dest)
    if offset >= 0 and method == 8:
        import zlib
        d = zlib.decompressobj(-15)
        with open(dest, 'rb') as i, open(dest + '.x', 'wb') as o:
            while b := i.read(1 << 20): o.write(d.decompress(b))
            o.write(d.flush())
        os.replace(dest + '.x', dest)
    got = os.path.getsize(dest)
    if got != size: raise IOError(f'{row[3]}: {got} bytes, expected {size}')


def ident(s): return '`' + s + '`'


def conversion(src, typ):
    """SQL for one column from the String `src`, and a condition that is true when a value was lost."""
    nullable = typ.startswith('Nullable(')
    t = typ[9:-1] if nullable else typ
    if 'String' in t: return src, None
    if t.startswith('DateTime'):
        # 2999/12/31 is AEMO's "for ever". DateTime64 ends in 2299, so it is stored as 2299-12-31.
        s = f"if({src} >= '2299', '2299/12/31 00:00:00', {src})"
        x = f"parseDateTime64BestEffortOrNull({s}, {3 if t.startswith('DateTime64(3') else 0}, 'Australia/Brisbane')"
        bad = [f'{x} IS NULL']
        # Some dates carry milliseconds the data model does not mention, and they can be all that tells two
        # keys apart.
        if not t.startswith('DateTime64(3'): bad.append(f"match({src}, '\\\\.0*[1-9]')")
        if not t.startswith('DateTime64'): bad.append(f'toYear({x}) NOT BETWEEN 1971 AND 2105')
        lost = f"{src} != '' AND ({' OR '.join(bad)})"
    elif t.startswith('Float'):
        x = f'toFloat64OrNull({src})'
        lost = f"{src} != '' AND {x} IS NULL"
    else:
        # Integers are sometimes written 1.0; a fraction in an integer column is a lost value.
        x = f"accurateCastOrNull(toFloat64OrNull({src}), '{t}')"
        lost = f"{src} != '' AND {x} IS NULL"
    q = t.replace("'", "\\'")
    x = f"CAST({x}, 'Nullable({q})')"
    return (x if nullable else f"ifNull({x}, CAST(0, '{q}'))"), lost


def repair_header(path):
    """A file over 4 GiB unpacked has a broken local header: AEMO's tool wrote both sizes as 8 bytes into fields
    of 4, over the lengths of the name and of the extra field and the first four bytes of the name. The central
    directory is right, and the data starts where it says. Their checksum is still compared by unzip."""
    with zipfile.ZipFile(path) as z:
        if len(z.infolist()) != 1: return
        i, end = z.infolist()[0], z.start_dir
    name = i.orig_filename.encode('cp437')
    if i.file_size < 1 << 32 or i.header_offset != 0 or 30 + len(name) + i.compress_size != end: return
    with open(path, 'r+b') as f:
        f.seek(18)
        if f.read(16) != struct.pack('<QQ', i.file_size, i.compress_size): return
        f.seek(18)
        f.write(struct.pack('<IIHH', min(i.compress_size, 0xffffffff), 0xffffffff, len(name), 0) + name)


def convert(path, row, columns, keys, work, out):
    repair_header(path)
    z = zipfile.ZipFile(path)
    names = [n for n in z.namelist() if n.upper().endswith('.CSV')]
    if len(names) != 1: raise IOError(f'{row[3]}: expected one CSV, found {z.namelist()}')
    with z.open(names[0]) as f:
        f.readline()
        header = f.readline().decode('latin1').strip().split(',')
    if header[0] != 'I':
        raise IOError(f'{row[3]}: no header line, found {header[:5]}')
    cols = [c.strip().strip('"').upper() for c in header[4:]]
    known = {c.upper(): t for c, t in columns}
    unknown = [c for c in cols if c and c not in known]
    if unknown: raise IOError(f'{row[3]}: columns the table does not have: {unknown}')

    # A key column that is not in the file would be the same in all of its rows, and they would replace
    # each other. AEMO did that to us: from 2021 BIDPEROFFER files hold BIDOFFERPERIOD. The exceptions were
    # added to a key later, and older rows are unique without them.
    missing = [c for c in keys if c.upper() not in cols and c.upper() not in LATE_KEYS]
    if missing: raise IOError(f'{row[3]}: no {missing} in the file, which is in the key of the table; it has {cols}')

    n = len(header)
    where = {c: f'c{i + 4}' for i, c in enumerate(cols)}
    month = row[0].replace('_', '-') + '-01'
    exprs, lost = [], []
    for c, t in columns:
        if c == 'archive_month':
            exprs.append(f"toDate('{month}') AS {ident(c)}")
            continue
        x, l = conversion(where.get(c.upper(), "''"), t)
        if (row[2], c.upper()) == ('MARKETNOTICEDATA', 'REASON'): x = f'tryBase64Decode({x})'  # the text of the notice
        exprs.append(f'{x} AS {ident(c)}')
        if l and c.upper() in where: lost.append((c, l))
    # throwIf inside the scan: a value that does not fit its column stops the file, it is not nulled.
    # ifNull, because a check that is NULL would neither stop the file nor let the row through.
    checks = ' OR '.join(f'ifNull({l}, 1)' for _, l in lost) or '0'
    structure = ', '.join(f'c{i} String' for i in range(n))
    q = (f"SELECT {', '.join(exprs)} FROM table WHERE c0 = 'D' "
         f"AND NOT throwIf({checks}, 'a value does not fit its column') FORMAT Native")
    tmp = tempfile.mkdtemp(prefix='chl-', dir=work)
    base = ['clickhouse', 'local', '--path', tmp, '--input-format', 'CSV', '--structure', structure,
            '--input_format_csv_allow_variable_number_of_columns', '1',
            '--input_format_csv_trim_whitespaces', '0',  # two EMSMASTER keys differ by a space
            '--max_threads', os.environ.get('AEMO_THREADS', '4')]
    # A second reader of the same stream counts the lines and keeps the trailer.
    unz = subprocess.Popen(['unzip', '-p', path], stdout=subprocess.PIPE)
    count = subprocess.Popen(
        ['awk', '-v', f'out={path}.count', '''{ print; if (/^D,/) d++; else if (/^I,/) i++; else if (!/^C,/) more++; last = $0; n++ }
           END { print n "\\t" more + 0 "\\t" d + 0 "\\t" i + 0 "\\t" last > out }'''],
        stdin=unz.stdout, stdout=subprocess.PIPE, env={**os.environ, 'LC_ALL': 'C'})
    unz.stdout.close()
    ch = subprocess.run(base + ['--query', q], stdin=count.stdout, stdout=out)
    count.stdout.close()
    rc = count.wait() or unz.wait() or ch.returncode
    subprocess.run(['rm', '-r', tmp])
    if rc:
        # Which column, and what was in it. Reads the file once more, on the way to a failure anyway.
        os.path.exists(path + '.count') and os.remove(path + '.count')
        os.mkdir(tmp)
        dq = "SELECT " + ', '.join(f"groupUniqArrayIf(3)({where[c.upper()]}, {l}) AS {ident(c)}" for c, l in lost) + \
             " FROM table WHERE c0 = 'D' FORMAT JSONEachRow" if lost else 'SELECT 1'
        unz = subprocess.Popen(['unzip', '-p', path], stdout=subprocess.PIPE)
        r = subprocess.run(base + ['--query', dq], stdin=unz.stdout, capture_output=True, text=True)
        subprocess.run(['rm', '-r', tmp])
        try: bad = {k: v for k, v in json.loads(r.stdout).items() if v}
        except Exception: bad = r.stderr[:300]
        raise IOError(f'{row[3]}: conversion failed; values that do not fit: {bad}')
    lines, more, rows, headers, last = open(path + '.count', encoding='latin1').read().rstrip('\r\n').split('\t', 4)
    os.remove(path + '.count')
    m = re.match(r'C,"?END OF REPORT"?,(\d+)', last)
    if not m: raise IOError(f'{row[3]}: truncated, the last line is {last[:80]!r}')
    # Some notices have line breaks in them. The trailer counts such a row once, and so does the reader above.
    if int(m.group(1)) not in (int(lines), int(lines) - int(more)): raise IOError(f'{row[3]}: {lines} lines, its trailer says {m.group(1)}')
    if headers != '1': raise IOError(f'{row[3]}: {headers} header lines')
    return int(rows)


def main():
    batch, structure, work, ledger = sys.argv[1:5]
    rows = [l.rstrip('\n').split('\t') for l in open(batch)]
    columns = [tuple(l.rstrip('\n').split('\t')) for l in open(structure)]
    keys = [c for c, _, k in columns if k == '1']
    columns = [(c, t) for c, t, _ in columns]
    out = sys.stdout.buffer
    with open(ledger, 'w') as led:
        for row in rows:
            path = os.path.join(work, re.sub(r'[^A-Za-z0-9_.]', '_', f'{row[0]}_{row[1]}_{row[3]}'))
            t0 = time.time()
            download(row, path)
            t1 = time.time()
            n = convert(path, row, columns, keys, work, out)
            os.remove(path)
            print(row[0], row[1], row[3], n, row[4], sep='\t', file=led, flush=True)
            log(f'{row[0]} {row[3]}: {n:,} rows, {int(row[4]) / 1e6:.1f} MB, download {t1 - t0:.0f} s, convert {time.time() - t1:.0f} s')


try:
    main()
except (IOError, zipfile.BadZipFile) as e:
    log('ERROR:', e)
    sys.exit(1)
