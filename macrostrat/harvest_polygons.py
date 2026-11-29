"""Harvest every Macrostrat geologic map polygon, a thousand map_ids per request.

    python3 -I harvest_polygons.py <out dir> <first map_id> <last map_id or 0> <stop after N empty blocks>

There is no bulk export of the map polygons: Macrostrat's own FAQ says so ("We don't have a great
way to bulk-download data ... our GIS dataset is huge"), and /geologic_units/map refuses a request
without a filter. It does accept a list of map_ids, though, and returns them with their geometry:
1,000 ids per request, about 11 MB and under two seconds for a dense block. map_ids are integers,
dense from roughly 0.6 M to 5.2 M as of 2026-11-29 (every 100,000th block between those probed full
or nearly so), so walking them in blocks of 1,000 is about 4,600 requests and gets everything.

Where to stop is not published. The walk starts at <first map_id> and, when <last map_id> is 0,
ends after <stop after N> consecutive empty blocks once it has seen a non-empty one - a million ids
of nothing at the default, an hour of cheap empty answers.

Each block is written to <out dir>/<start>.jsonl.gz (or an empty <start>.empty marker) through a
temporary name, so an interrupted harvest resumes at the first block without a file. One request
at a time; a block that still fails after six tries ends the harvest with a non-zero exit, because
the next block would almost certainly fail the same way (see loaders-burn-queue-on-block).

Rows are JSONEachRow, the properties as the API gives them plus geometry_type and geom, the
polygon normalised to a MultiPolygon. A summary goes to <out dir>/summary.json at the end.
"""
import gzip
import json
import os
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get('MACRO_API', 'https://macrostrat.org/api/v2')
UA = 'ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)'
BLOCK = 1000


def fetch(start):
    ids = ','.join(str(i) for i in range(start, start + BLOCK))
    url = f'{API}/geologic_units/map?map_id={ids}&format=geojson_bare'
    delay = 5
    for attempt in range(6):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=600) as r:
                d = json.load(r)
            if isinstance(d, dict) and 'error' in d:
                raise RuntimeError(f'API error: {json.dumps(d["error"])[:200]}')
            return d.get('features') or []
        except (urllib.error.URLError, RuntimeError, TimeoutError, json.JSONDecodeError, ConnectionError) as e:
            code = getattr(e, 'code', None)
            print(f'block {start}: attempt {attempt + 1} failed: {code or ""} {e}', file=sys.stderr)
            if code in (400, 403, 404):
                break
            time.sleep(delay)
            delay *= 2
    sys.exit(f'block {start}: giving up; the harvest stops here and resumes from this block next time')


def xy(p):
    return [float(p[0]), float(p[1])]


def row(feat):
    p = dict(feat.get('properties') or {})
    g = feat.get('geometry') or {}
    t, c = g.get('type'), g.get('coordinates')
    if t == 'Polygon':
        geom = [[[xy(q) for q in ring] for ring in c]]
    elif t == 'MultiPolygon':
        geom = [[[xy(q) for q in ring] for ring in poly] for poly in c]
    else:
        geom = []
    p['geometry_type'] = t or ''
    p['geom'] = geom
    return json.dumps(p, ensure_ascii=False, separators=(',', ':'))


def main():
    out, first, last, stop_after = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    os.makedirs(out, exist_ok=True)
    start = first - first % BLOCK
    seen = empty_run = blocks = features = fetched = 0
    last_nonempty = None
    while True:
        if last and start > last:
            break
        if not last and seen and empty_run >= stop_after:
            break
        data, marker = f'{out}/{start}.jsonl.gz', f'{out}/{start}.empty'
        if os.path.exists(marker):
            n = 0
        elif os.path.exists(data):
            with gzip.open(data, 'rt') as f:
                n = sum(1 for _ in f)
        else:
            feats = fetch(start)
            fetched += 1
            n = len(feats)
            if n:
                tmp = data + '.tmp'
                with gzip.open(tmp, 'wt', compresslevel=3) as f:
                    for feat in feats:
                        f.write(row(feat) + '\n')
                os.replace(tmp, data)
            else:
                open(marker, 'w').close()
        blocks += 1
        features += n
        if n:
            seen, empty_run, last_nonempty = 1, 0, start
        else:
            empty_run += 1
        if blocks % 100 == 0:
            print(f'harvest: block {start}, {blocks} blocks, {features} polygons, {fetched} requests this run', file=sys.stderr)
        start += BLOCK
    summary = dict(first=first, last_block=start - BLOCK, last_nonempty_block=last_nonempty, blocks=blocks,
                   polygons=features, requests_this_run=fetched)
    with open(f'{out}/summary.json', 'w') as f:
        json.dump(summary, f)
    print(f'harvest done: {json.dumps(summary)}', file=sys.stderr)


if __name__ == '__main__':
    main()
