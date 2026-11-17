#!/usr/bin/env python3
"""Turn one Natural Earth GeoJSON layer into JSONEachRow on stdout.

    parse.py <file.geojson> <scale> <layer>

prints a JSON summary on stderr: {"features": n, "types": {...}, "keys": [...]}

GeoJSON coordinate arrays go straight into ClickHouse geo columns through JSONEachRow - a
MultiPolygon's [[[[x,y],...]]] is exactly Array(Array(Array(Tuple(Float64, Float64)))) - so
nothing here converts to WKT and back. All this does is normalise the singular forms to the
plural ones, so that each column has one type:

    Polygon    -> MultiPolygon of one        LineString -> MultiLineString of one
    MultiPoint -> one row per point          GeometryCollection -> recursed into

Natural Earth mixes Polygon and MultiPolygon inside a single layer - 148 and 29 of them in the
110m countries file - so this is not a theoretical case. `geometry_type` keeps what the source
said, because the stored value cannot: a Polygon and a MultiLineString are the same array of
arrays of points once they are in a `Geometry` column.
"""
import json
import sys

# The layers do not agree on what the name column is called. In priority order.
NAME_KEYS = ('NAME_EN', 'NAME', 'name', 'ADMIN', 'NAME_LONG', 'SOVEREIGNT', 'label', 'LABEL')


def as_text(v):
    if v is None:
        return ''
    if isinstance(v, str):
        return v
    if isinstance(v, bool):
        return '1' if v else '0'
    if isinstance(v, (int, float)):
        return repr(v) if isinstance(v, float) else str(v)
    return json.dumps(v, ensure_ascii=False)


def xy(pos):
    """GeoJSON positions may carry a third element; a ClickHouse Point is two."""
    return [float(pos[0]), float(pos[1])]


def ring(r):
    return [xy(p) for p in r]


def emit_geometry(geom, base, out, counts):
    """Write rows for one geometry. The stored shape is normalised; the type is kept as given."""
    if not geom:
        return
    t = geom.get('type')
    c = geom.get('coordinates')
    if t == 'GeometryCollection':
        for g in geom.get('geometries') or []:
            emit_geometry(g, base, out, counts)
        return
    if c is None:
        return
    if t == 'Polygon':
        rows = [[[ring(r) for r in c]]]
    elif t == 'MultiPolygon':
        rows = [[[ring(r) for r in poly] for poly in c]]
    elif t == 'LineString':
        rows = [[ring(c)]]
    elif t == 'MultiLineString':
        rows = [[ring(l) for l in c]]
    elif t == 'Point':
        rows = [xy(c)]
    elif t == 'MultiPoint':
        rows = [xy(p) for p in c]
    else:
        sys.stderr.write(f'unhandled geometry type {t}\n')
        return
    for shape in rows:
        out.write(json.dumps(dict(base, geometry_type=t, geom=shape), ensure_ascii=False) + '\n')
        counts[t] = counts.get(t, 0) + 1


def main():
    path, scale, layer = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(path, encoding='utf-8') as f:
        doc = json.load(f)
    out = sys.stdout
    counts = {}
    keys = set()
    for feat in doc.get('features') or []:
        props = feat.get('properties') or {}
        keys.update(props.keys())
        name = ''
        for k in NAME_KEYS:
            if props.get(k):
                name = str(props[k])
                break
        base = {
            'scale': scale,
            'layer': layer,
            'name': name,
            'featurecla': as_text(props.get('featurecla') or props.get('FEATURECLA') or ''),
            'properties': {k: as_text(v) for k, v in props.items()},
        }
        emit_geometry(feat.get('geometry'), base, out, counts)
    sys.stderr.write(json.dumps({
        'features': sum(counts.values()), 'types': counts, 'keys': sorted(keys)}) + '\n')


if __name__ == '__main__':
    main()
