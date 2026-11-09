#!/usr/bin/env python3
"""Turn a TIGER/Line ZCTA shapefile into TSV for ClickHouse.

    convert.py <basename-without-extension> <vintage-year> > zcta.tsv

Reads the .shp and the .dbf directly. There is no ogr2ogr on this machine and pip is
externally managed, and both formats are simple enough that a reader is shorter than the
argument for a dependency: the .shp is a header and a run of records, the .dbf is dBase III.

The geometry comes out as a ClickHouse MultiPolygon literal - [[[(x,y),…],[hole…]],…] -
so the column can be a real MultiPolygon and pointInPolygon works on it.

Ring orientation is what separates an island from a hole. The shapefile specification says an
outer ring is clockwise and a hole is counter-clockwise, measured in the usual screen sense;
with the shoelace formula on (longitude, latitude) that makes an outer ring NEGATIVE. Every
ring that is not a hole starts a new polygon, and the holes that follow belong to it.

Prints `rows=… rings=… points=…` to stderr at the end.
"""
import struct
import sys


def dbf_records(path):
    """Field names and rows of a dBase III file."""
    with open(path, 'rb') as f:
        header = f.read(32)
        count, header_len, record_len = struct.unpack('<xxxxI HH', header[:12])
        fields = []
        while True:
            d = f.read(32)
            if d[0:1] in (b'\r', b''):
                break
            name = d[:11].split(b'\0')[0].decode('latin-1')
            fields.append((name, d[16]))
        f.seek(header_len)
        for _ in range(count):
            rec = f.read(record_len)
            if not rec or rec[:1] == b'*':      # deleted
                continue
            out, pos = {}, 1
            for name, size in fields:
                out[name] = rec[pos:pos + size].decode('latin-1').strip()
                pos += size
            yield out


def shp_polygons(path):
    """One (parts, points) pair per record, in file order."""
    with open(path, 'rb') as f:
        f.seek(100)                              # fixed header
        while True:
            head = f.read(8)
            if len(head) < 8:
                return
            _, length = struct.unpack('>II', head)
            body = f.read(length * 2)
            shape_type = struct.unpack('<I', body[:4])[0]
            if shape_type == 0:                  # null shape
                yield [], []
                continue
            if shape_type != 5:
                raise SystemExit('unexpected shape type %d in %s' % (shape_type, path))
            n_parts, n_points = struct.unpack('<II', body[36:44])
            parts = struct.unpack('<%dI' % n_parts, body[44:44 + 4 * n_parts])
            off = 44 + 4 * n_parts
            pts = struct.unpack('<%dd' % (2 * n_points), body[off:off + 16 * n_points])
            yield parts, pts


def rings_of(parts, pts):
    for i, start in enumerate(parts):
        end = parts[i + 1] if i + 1 < len(parts) else len(pts) // 2
        yield [(pts[2 * j], pts[2 * j + 1]) for j in range(start, end)]


def signed_area(ring):
    s = 0.0
    for i in range(len(ring)):
        x1, y1 = ring[i]
        x2, y2 = ring[(i + 1) % len(ring)]
        s += x1 * y2 - x2 * y1
    return s / 2.0


def literal(parts, pts):
    polys, n_rings, n_points = [], 0, 0
    for ring in rings_of(parts, pts):
        if len(ring) < 4:
            continue
        n_rings += 1
        n_points += len(ring)
        body = '[' + ','.join('(%r,%r)' % p for p in ring) + ']'
        if signed_area(ring) < 0 or not polys:   # outer ring, or a stray hole first
            polys.append([body])
        else:
            polys[-1].append(body)
    return ('[' + ','.join('[' + ','.join(p) + ']' for p in polys) + ']',
            n_rings, n_points)


def main():
    base, year = sys.argv[1], sys.argv[2]
    out = sys.stdout
    rows = rings = points = 0
    attrs = dbf_records(base + '.dbf')
    for (parts, pts), a in zip(shp_polygons(base + '.shp'), attrs):
        # ZCTA5CE10 in the 2010-census vintages, ZCTA5CE20 in the 2020-census ones.
        code = a.get('ZCTA5CE20') or a.get('ZCTA5CE10') or a.get('ZCTA5CE') or ''
        if not code or not parts:
            continue
        geom, r, p = literal(parts, pts)
        rows += 1
        rings += r
        points += p
        out.write('\t'.join((
            year, code,
            a.get('ALAND20') or a.get('ALAND10') or a.get('ALAND') or '0',
            a.get('AWATER20') or a.get('AWATER10') or a.get('AWATER') or '0',
            (a.get('INTPTLAT20') or a.get('INTPTLAT10') or a.get('INTPTLAT') or '0').lstrip('+'),
            (a.get('INTPTLON20') or a.get('INTPTLON10') or a.get('INTPTLON') or '0').lstrip('+'),
            geom,
        )) + '\n')
    print('rows=%d rings=%d points=%d' % (rows, rings, points), file=sys.stderr)


if __name__ == '__main__':
    main()
