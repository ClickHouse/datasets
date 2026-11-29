"""Any table file of an mrdata.usgs.gov download -> JSONEachRow rows for usgs_mrdata_records.

    python3 -I records.py <source> <file>...     rows on stdout, one JSON summary line per file on stderr

Reads three kinds of file, because that is what the downloads hold:

  .csv   comma-separated, quoted, with a header (the deposit compilations)
  .txt   tab-separated, double-quoted, with a header (MRDS's relational dump)
  .dbf   dBASE, for the downloads that are only shapefiles (ARDF, copper smelters, USMIN topo
         features). Where the table has no latitude/longitude columns, the .shp beside it is read
         for the position, and a polygon's outline is kept.

Every column goes into `fields` verbatim, as a string; empty values are left out. The few things
every table can be asked are pulled out as columns: the record id the table is keyed on and a
position. Text is decoded as UTF-8 and, for a file that is not valid UTF-8, as Windows-1252,
which is what the older compilations were written in; the summary says which.
"""
import csv
import io
import json
import math
import os
import struct
import sys

csv.field_size_limit(1 << 30)

ID_COLUMNS = ['rec_id', 'rec_no', 'recno', 'site_id', 'gid', 'dep_id', 'ardf_num', 'id']
LAT_COLUMNS = ['wgs84_lat', 'latitude', 'lat_dec']
LON_COLUMNS = ['wgs84_lon', 'longitude', 'lon_dec']


def pick(names, wanted):
    low = {n.lower(): n for n in names}
    for w in wanted:
        if w in low:
            return low[w]
    return None


def number(s):
    try:
        v = float(s)
    except (TypeError, ValueError):
        return None
    return v if math.isfinite(v) else None


def decode(raw):
    try:
        return raw.decode('utf-8'), 'utf-8'
    except UnicodeDecodeError:
        return raw.decode('cp1252', 'replace'), 'cp1252'


def datum_of(path):
    prj = os.path.splitext(path)[0] + '.prj'
    if not os.path.exists(prj):
        return ''
    text = open(prj, encoding='latin-1').read()
    i = text.find('DATUM["')
    return text[i + 7:text.find('"', i + 7)] if i >= 0 else ''


def text_rows(path):
    text, enc = decode(open(path, 'rb').read())
    if text.startswith('﻿'):
        text = text[1:]
    delim = '\t' if path.lower().endswith('.txt') else ','
    reader = csv.reader(io.StringIO(text, newline=''), delimiter=delim)
    header = next(reader, None)
    if header is None:
        return [], [], enc
    header = [h.strip() for h in header]
    return header, ([c for c in row] for row in reader if row), enc


def dbf_rows(path):
    raw = open(path, 'rb').read()
    n, hlen, rlen = struct.unpack('<IHH', raw[4:12])
    fields, i = [], 32
    while raw[i] != 0x0D:
        fields.append((raw[i:i + 11].split(b'\0')[0].decode('ascii'), raw[i + 16]))
        i += 32
    try:
        raw[hlen:hlen + n * rlen].decode('utf-8')
        enc = 'utf-8'
    except UnicodeDecodeError:
        enc = 'cp1252'

    def gen():
        for k in range(n):
            rec = raw[hlen + k * rlen: hlen + (k + 1) * rlen]
            if len(rec) < rlen:
                raise SystemExit(f'{path}: truncated at record {k} of {n}')
            if rec[0:1] == b'*':
                yield None
                continue
            out, pos = [], 1
            for _name, ln in fields:
                out.append(rec[pos:pos + ln].decode(enc, 'replace').strip())
                pos += ln
            yield out
    return [f[0] for f in fields], gen(), enc


def shp_shapes(path):
    """Yields (lon, lat, outline) per record: a point, or a polygon's bbox centre and rings."""
    with open(path, 'rb') as f:
        f.seek(100)
        while True:
            h = f.read(8)
            if len(h) < 8:
                return
            _num, words = struct.unpack('>II', h)
            body = f.read(words * 2)
            t = struct.unpack('<i', body[:4])[0]
            if t == 0:
                yield None, None, []
            elif t in (1, 11, 21):
                x, y = struct.unpack('<2d', body[4:20])
                yield x, y, []
            elif t in (5, 15, 25, 3, 13, 23):
                nparts, npoints = struct.unpack('<ii', body[36:44])
                parts = list(struct.unpack(f'<{nparts}i', body[44:44 + 4 * nparts]))
                off = 44 + 4 * nparts
                pts = struct.unpack(f'<{2 * npoints}d', body[off:off + 16 * npoints])
                xy = list(zip(pts[0::2], pts[1::2]))
                xs, ys = pts[0::2], pts[1::2]
                cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
                if t in (3, 13, 23):  # polylines: a position, no outline
                    yield cx, cy, []
                    continue
                rings = [xy[s:e] for s, e in zip(parts, parts[1:] + [npoints])]
                polys = []
                for r in rings:
                    area = sum(x1 * y2 - x2 * y1 for (x1, y1), (x2, y2) in zip(r, r[1:])) / 2
                    if area <= 0 or not polys:  # clockwise = outer ring in a shapefile
                        polys.append([r])
                    else:
                        polys[-1].append(r)
                yield cx, cy, [[[list(p) for p in r] for r in poly] for poly in polys]
            else:
                raise SystemExit(f'{path}: shape type {t} is not handled')


def main():
    source = sys.argv[1]
    for path in sys.argv[2:]:
        name = os.path.splitext(os.path.basename(path))[0]
        if path.lower().endswith('.dbf'):
            header, rows, enc = dbf_rows(path)
        else:
            header, rows, enc = text_rows(path)
        idc = pick(header, ID_COLUMNS)
        latc, lonc = pick(header, LAT_COLUMNS), pick(header, LON_COLUMNS)
        shapes = None
        shp = os.path.splitext(path)[0] + '.shp'
        if path.lower().endswith('.dbf') and (latc is None or lonc is None) and os.path.exists(shp):
            shapes = shp_shapes(shp)
        datum = datum_of(path)
        n = bad = 0
        for i, row in enumerate(rows, 1):
            shape = next(shapes) if shapes is not None else None
            if row is None:  # a deleted dBASE record
                continue
            if len(row) != len(header):
                bad += 1
                row = (row + [''] * len(header))[:len(header)]
            rec = dict(zip(header, row))
            lat = lon = None
            outline = []
            if latc and lonc:
                lat, lon = number(rec.get(latc)), number(rec.get(lonc))
            elif shape is not None:
                lon, lat, outline = shape
            print(json.dumps({
                'source': source,
                'file': name,
                'row_number': i,
                'record_id': rec.get(idc, '') if idc else '',
                'latitude': lat,
                'longitude': lon,
                'datum': datum,
                'fields': {k: v for k, v in rec.items() if v != '' and k},
                'outline': outline,
            }, separators=(',', ':'), ensure_ascii=False))
            n += 1
        print(json.dumps({'source': source, 'file': name, 'rows': n, 'ragged': bad,
                          'encoding': enc, 'id_column': idc or '',
                          'position': f'{latc},{lonc}' if latc else ('shp' if shapes else '')}),
              file=sys.stderr)


if __name__ == '__main__':
    main()
