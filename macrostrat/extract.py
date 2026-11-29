"""Turn a Macrostrat API v2 response into JSONEachRow for ClickHouse.

    python3 -I extract.py records  <response.json> [<kind>]   >> out.jsonl
    python3 -I extract.py features <response.json> [points]   >> out.jsonl

`records` reads {"success": {"data": [...]}} and writes {"doc": "<the record as JSON>"} per record;
with a kind (the definitions table) it adds "kind", "id" (the record's own *_id field) and "name".

`features` reads a GeoJSON FeatureCollection (format=geojson, wrapped in "success"/"data" or bare)
and writes {"doc": "<properties as JSON>", "geometry_type": ..., "geom": ...}.
Polygons are normalised to a MultiPolygon of one, so a column of type MultiPolygon holds every row;
geometry_type keeps what the source said; a Point leaves geom empty. With `points` (the fossils)
only lng and lat are written, from the Point.

The number of records written goes to stderr as "records <n>", and the loader holds the insert to
it. A response that is not a success - Macrostrat answers errors with HTTP 200 and {"error": ...}
as often as not - exits non-zero.
"""
import json
import sys


def load(path):
    with open(path, 'rb') as f:
        d = json.load(f)
    if isinstance(d, dict) and 'error' in d:
        sys.exit(f'{path}: the API answered with an error: {json.dumps(d["error"])[:300]}')
    if isinstance(d, dict) and 'success' in d:
        d = d['success'].get('data')
    return d


def xy(p):
    return [float(p[0]), float(p[1])]


def multipolygon(g):
    t = g.get('type') if g else None
    c = g.get('coordinates') if g else None
    if t == 'Polygon':
        return t, [[[xy(p) for p in ring] for ring in c]]
    if t == 'MultiPolygon':
        return t, [[[xy(p) for p in ring] for ring in poly] for poly in c]
    return t, []


ID_FIELDS = ('lith_att_id', 'lith_id', 'environ_id', 'econ_id', 'structure_id', 'grain_id', 'measure_id',
             'plate_id', 'timescale_id', 'project_id', 'col_group_id')
NAME_FIELDS = ('name', 'timescale', 'project', 'grain_name', 'col_group')


def main():
    mode, path = sys.argv[1], sys.argv[2]
    kind = sys.argv[3] if len(sys.argv) > 3 else None
    d = load(path)
    out = sys.stdout
    n = 0
    if mode == 'records':
        if not isinstance(d, list):
            sys.exit(f'{path}: expected a list of records, got {type(d).__name__}')
        for rec in d:
            row = {'doc': json.dumps(rec, ensure_ascii=False, separators=(',', ':'))}
            if kind:
                idf = next((k for k in ID_FIELDS if k in rec), None)
                if idf is None:
                    sys.exit(f'{path}: a {kind} record has no id field: {row["doc"][:200]}')
                row['kind'] = kind
                row['id'] = int(rec[idf])
                row['name'] = str(next((rec[k] for k in NAME_FIELDS if rec.get(k) is not None), ''))
            out.write(json.dumps(row, ensure_ascii=False) + '\n')
            n += 1
    elif mode == 'features':
        if isinstance(d, dict) and d.get('type') == 'FeatureCollection':
            d = d['features']
        if not isinstance(d, list):
            sys.exit(f'{path}: expected a FeatureCollection')
        for feat in d:
            g = feat.get('geometry')
            row = {'doc': json.dumps(feat.get('properties') or {}, ensure_ascii=False, separators=(',', ':'))}
            if kind == 'points':
                ok = bool(g) and g.get('type') == 'Point'
                row['lng'], row['lat'] = xy(g['coordinates']) if ok else (None, None)
            elif g and g.get('type') == 'Point':
                row['geometry_type'] = 'Point'
                row['geom'] = []
            else:
                row['geometry_type'], row['geom'] = multipolygon(g)
                row['geometry_type'] = row['geometry_type'] or ''
            out.write(json.dumps(row, ensure_ascii=False) + '\n')
            n += 1
    else:
        sys.exit(f'unknown mode {mode}')
    print(f'records {n}', file=sys.stderr)


if __name__ == '__main__':
    main()
