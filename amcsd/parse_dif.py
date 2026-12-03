"""dif.zip -> one JSON line per powder pattern, for amcsd_powder_patterns.

    python3 -I parse_dif.py dif.zip out.ndjson

Each .dif file is the X-ray powder pattern XPOW computed from one AMCSD structure: a header (the
citation lines, _database_code_amcsd, CELL PARAMETERS, SPACE GROUP, X-RAY WAVELENGTH, and in the
current layout Cell Volume, Density, MAX. ABS. INTENSITY / VOLUME**2 and RIR), then a table of
peaks. The current layout has seven columns (2-THETA INTENSITY D-SPACING H K L Multiplicity); 471
older files have six (no multiplicity), an atom table, and BOUNDS ON TWO THETA instead of RIR.
A peak line that is not all numbers stops the run; nothing is dropped silently. Numbers are kept
as text and converted in ClickHouse. Prints `parse: <n> rows` to stderr.
"""
import json, re, sys, zipfile

NAME = re.compile(r'^(?P<name>.*)__(?P<id>\d{7})\.dif$')
NUM = r'-?\d+(?:\.\d*)?'
PEAK7 = re.compile(r'^\s*(%s)\s+(%s)\s+(%s)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s+(\d+)\s*$' % (NUM, NUM, NUM))
PEAK6 = re.compile(r'^\s*(%s)\s+(%s)\s+(%s)\s+(-?\d+)\s+(-?\d+)\s+(-?\d+)\s*$' % (NUM, NUM, NUM))


def field(lines, label):
    for l in lines:
        s = l.strip()
        if s.startswith(label + ':'):
            return s[len(label) + 1:].strip()
    return ''


def parse(fname, text, mtime):
    m = NAME.match(fname)
    if not m:
        raise ValueError('%s: unexpected file name' % fname)
    lines = text.splitlines()
    try:
        start = next(i for i, l in enumerate(lines) if '2-THETA' in l)
    except StopIteration:
        raise ValueError('%s: no peak table' % fname)
    seven = 'Multiplicity' in lines[start]
    pat = PEAK7 if seven else PEAK6
    cols = [[] for _ in range(7)]
    for l in lines[start + 1:]:
        if l.strip().startswith('===='):
            break
        if not l.strip():
            continue
        p = pat.match(l)
        if not p:
            raise ValueError('%s: unreadable peak line %r' % (fname, l))
        for i, v in enumerate(p.groups()):
            cols[i].append(v)
    else:
        raise ValueError('%s: the peak table has no closing rule' % fname)
    head = lines[:start]
    code = ''
    for l in head:
        c = re.search(r'_database_code_amcsd\s+(\d+)', l)
        if c:
            code = c.group(1)
            break
    cell = field(head, 'CELL PARAMETERS').split()
    if len(cell) != 6:
        raise ValueError('%s: CELL PARAMETERS has %d numbers' % (fname, len(cell)))
    # The citation block: the lines above the first blank line, without the database code line.
    cite = []
    for l in head:
        if not l.strip():
            break
        if '_database_code_amcsd' not in l:
            cite.append(l.strip())
    return {
        'amcsd_id': m.group('id'), 'file_name': fname, 'file_time': '%04d-%02d-%02d %02d:%02d:%02d' % mtime,
        'name': m.group('name'), 'database_code': code, 'citation': '\n'.join(cite),
        'a': cell[0], 'b': cell[1], 'c': cell[2], 'alpha': cell[3], 'beta': cell[4], 'gamma': cell[5],
        'space_group': field(head, 'SPACE GROUP'), 'wavelength': field(head, 'X-RAY WAVELENGTH'),
        'cell_volume': field(head, 'Cell Volume'), 'density': field(head, 'Density (g/cm3)'),
        'max_abs_intensity': field(head, 'MAX. ABS. INTENSITY / VOLUME**2'), 'rir': field(head, 'RIR'),
        'two_theta': cols[0], 'intensity': cols[1], 'd_spacing': cols[2],
        'h': cols[3], 'k': cols[4], 'l': cols[5], 'multiplicity': cols[6] if seven else [],
        'dif': text,
    }


def main():
    src, out = sys.argv[1], sys.argv[2]
    n = 0
    with zipfile.ZipFile(src) as z, open(out, 'w') as f:
        for info in z.infolist():
            if info.is_dir():
                continue
            if not info.filename.endswith('.dif'):
                raise SystemExit('parse_dif: unexpected member %s' % info.filename)
            # Mostly ASCII; one file is UTF-8 (Jáchymov), one Latin-1 (Désor).
            raw = z.read(info)
            try:
                text = raw.decode('utf-8')
            except UnicodeDecodeError:
                text = raw.decode('latin-1')
            f.write(json.dumps(parse(info.filename, text, info.date_time), ensure_ascii=False) + '\n')
            n += 1
    print('parse: %d rows' % n, file=sys.stderr)


if __name__ == '__main__':
    main()
