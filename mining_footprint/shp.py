"""Tang & Werner's shapefile -> JSONEachRow rows for mining_polygons, in WGS 84.

    python3 -I shp.py <file.shp> <file.dbf>   rows on stdout, a JSON summary on stderr

Standard library only: a shapefile is a fixed binary layout and a .dbf a fixed-width table, and
neither needs GDAL to read. Only polygon shapes (5, 15, 25) are accepted; anything else stops the
load rather than being skipped, because the source is all polygons and a different shape means
the file is not what this was written for.

The coordinates are EASE-Grid Global as ESRI writes it - cylindrical equal-area on the WGS 84
ellipsoid with standard parallel 30 degrees - and are inverted with Snyder's ellipsoidal formulas
(Map Projections: A Working Manual, eqs. 10-15, 10-19 and 3-18). A spherical inversion would put
mid-latitude mines several kilometres out; the monitor's area check is what would notice.

Rings are grouped the way the format defines them: a clockwise ring starts a polygon and a
counter-clockwise ring is a hole in the polygon before it whose bounding box contains it.
"""
import json
import math
import struct
import sys

A = 6378137.0
F = 1 / 298.257223563
E2 = F * (2 - F)
E = math.sqrt(E2)
PHI1 = math.radians(30.0)
K0 = math.cos(PHI1) / math.sqrt(1 - E2 * math.sin(PHI1) ** 2)
QP = (1 - E2) * (1 / (1 - E2) - (1 / (2 * E)) * math.log((1 - E) / (1 + E)))
C2 = E2 / 3 + 31 * E2 ** 2 / 180 + 517 * E2 ** 3 / 5040
C4 = 23 * E2 ** 2 / 360 + 251 * E2 ** 3 / 3780
C6 = 761 * E2 ** 3 / 45360


def inverse(x, y):
    lon = math.degrees(x / (A * K0))
    s = 2 * y * K0 / (A * QP)
    beta = math.asin(max(-1.0, min(1.0, s)))
    phi = beta + C2 * math.sin(2 * beta) + C4 * math.sin(4 * beta) + C6 * math.sin(6 * beta)
    return lon, math.degrees(phi)


def signed_area(ring):
    s = 0.0
    for (x1, y1), (x2, y2) in zip(ring, ring[1:]):
        s += x1 * y2 - x2 * y1
    return s / 2


def bbox(ring):
    xs = [p[0] for p in ring]
    ys = [p[1] for p in ring]
    return min(xs), min(ys), max(xs), max(ys)


def inside(b, outer):
    return b[0] >= outer[0] and b[1] >= outer[1] and b[2] <= outer[2] and b[3] <= outer[3]


def dbf_records(path):
    with open(path, 'rb') as f:
        head = f.read(32)
        n, hlen, rlen = struct.unpack('<IHH', head[4:12])
        fields = []
        while True:
            d = f.read(32)
            if d[0] == 0x0D:
                break
            fields.append((d[:11].split(b'\0')[0].decode('ascii'), chr(d[11]), d[16]))
        f.seek(hlen)
        for _ in range(n):
            rec = f.read(rlen)
            if len(rec) < rlen:
                raise SystemExit(f'{path}: truncated after {_} of {n} records')
            out, pos = {}, 1  # byte 0 is the deletion flag
            for name, _t, ln in fields:
                out[name] = rec[pos:pos + ln].decode('utf-8', 'replace').strip()
                pos += ln
            yield rec[0:1] == b'*', out


def shp_records(path):
    with open(path, 'rb') as f:
        f.seek(100)
        while True:
            h = f.read(8)
            if not h:
                return
            if len(h) < 8:
                raise SystemExit(f'{path}: truncated record header')
            num, words = struct.unpack('>II', h)
            body = f.read(words * 2)
            if len(body) < words * 2:
                raise SystemExit(f'{path}: record {num} truncated')
            stype = struct.unpack('<i', body[:4])[0]
            if stype == 0:
                yield num, None
                continue
            if stype not in (5, 15, 25):
                raise SystemExit(f'{path}: record {num} is shape type {stype}, not a polygon')
            nparts, npoints = struct.unpack('<ii', body[36:44])
            parts = list(struct.unpack(f'<{nparts}i', body[44:44 + 4 * nparts]))
            off = 44 + 4 * nparts
            pts = struct.unpack(f'<{2 * npoints}d', body[off:off + 16 * npoints])
            xy = list(zip(pts[0::2], pts[1::2]))
            rings = [xy[s:e] for s, e in zip(parts, parts[1:] + [npoints])]
            yield num, rings


def main():
    shp, dbf = sys.argv[1], sys.argv[2]
    rows = empty = holes = multi = orphan = 0
    for (num, rings), (deleted, attrs) in zip(shp_records(shp), dbf_records(dbf)):
        if deleted or not rings:
            empty += 1
            continue
        polys = []  # [(outer bbox, [rings])]
        for r in rings:
            if len(r) < 4:
                continue
            if signed_area(r) <= 0:  # clockwise: an outer ring
                polys.append((bbox(r), [r]))
            else:
                b = bbox(r)
                host = next((p for p in reversed(polys) if inside(b, p[0])), None)
                if host is None:
                    # A counter-clockwise ring with nothing around it: the file has it the wrong
                    # way round. Keep it as an outer ring rather than lose the area.
                    orphan += 1
                    polys.append((b, [r]))
                else:
                    host[1].append(r)
                    holes += 1
        if not polys:
            empty += 1
            continue
        multi += len(polys) > 1
        geom = [[[list(inverse(x, y)) for x, y in ring] for ring in p[1]] for p in polys]
        lons = [pt[0] for p in geom for pt in p[0]]
        lats = [pt[1] for p in geom for pt in p[0]]
        print(json.dumps({
            'source': 'tang_werner',
            'feature_id': int(float(attrs.get('OBJECTID') or num)),
            'label': attrs.get('Name', ''),
            'area_km2': float(attrs.get('Shape_Area') or 'nan') / 1e6,
            'geom': geom,
            'lon': (min(lons) + max(lons)) / 2,
            'lat': (min(lats) + max(lats)) / 2,
        }, separators=(',', ':')))
        rows += 1
    print(json.dumps({'rows': rows, 'empty': empty, 'holes': holes, 'multipart': multi,
                      'orphan_holes': orphan}), file=sys.stderr)


if __name__ == '__main__':
    main()
