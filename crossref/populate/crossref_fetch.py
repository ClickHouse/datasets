#!/usr/bin/env python3
"""Fetch Crossref works as JSONL, one file per partition.

Crossref asks that bulk consumers take the annual public data file rather than walk the API, and the
loader will use it when it is available (see the README). The API is here for the incremental update
and for loading a bounded slice without 200 GB of BitTorrent: it is partitioned by publication month
so the partitions can run in parallel - a cursor cannot be parallelised within one filter - and each
one writes its own file, so nothing interleaves and an interrupted run resumes at partition
granularity.

  crossref_fetch.py <outdir> <from YYYY-MM-DD> <until YYYY-MM-DD> [--field index|pub] [--jobs N]
"""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

API = "https://api.crossref.org/works"
# The polite pool: identifying yourself gets a separate, better-behaved rate limit.
UA = os.environ.get("CROSSREF_UA", "ClickHouse datasets project (+https://github.com/ClickHouse/datasets; mailto:milovidov@clickhouse.com)")
ROWS = int(os.environ.get("CROSSREF_ROWS", "1000"))


def get(params):
    url = API + "?" + urllib.parse.urlencode(params)
    last = None
    for attempt in range(8):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=300) as r:
                return json.loads(r.read())["message"]
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError, json.JSONDecodeError, ConnectionError) as e:
            code = getattr(e, "code", None)
            if code in (400, 404):          # a filter the API rejects will not start working
                raise
            time.sleep(min(60, 2 ** attempt))
            last = e
    raise RuntimeError(f"giving up on {url}: {last}")


def partition(outdir, field, lo, hi):
    """One month, cursored to exhaustion, into <outdir>/<lo>.jsonl."""
    tmp = os.path.join(outdir, f"{lo}.jsonl.part")
    final = os.path.join(outdir, f"{lo}.jsonl")
    if os.path.exists(final):
        return lo, -1                        # already fetched by an earlier run
    cursor, n, last = "*", 0, None
    with open(tmp, "w", encoding="utf-8") as out:
        while True:
            m = get({"filter": f"from-{field}-date:{lo},until-{field}-date:{hi}",
                     "rows": ROWS, "cursor": cursor})
            items = m.get("items") or []
            for it in items:
                out.write(json.dumps(it, ensure_ascii=False, separators=(",", ":")) + "\n")
            n += len(items)
            cursor = m.get("next-cursor")
            if not items or not cursor:
                break
            print(f"{lo}: {n}/{m.get('total-results')}", file=sys.stderr, flush=True)
    os.replace(tmp, final)
    return lo, n


def months(frm, until):
    y, m = int(frm[:4]), int(frm[5:7])
    ey, em = int(until[:4]), int(until[5:7])
    while (y, m) <= (ey, em):
        ny, nm = (y + 1, 1) if m == 12 else (y, m + 1)
        lo = f"{y:04d}-{m:02d}-01"
        hi = f"{ny:04d}-{nm:02d}-01"         # until-*-date is inclusive; overlap is harmless
        yield max(lo, frm), min(hi, until)
        y, m = ny, nm


def main():
    outdir, frm, until = sys.argv[1], sys.argv[2], sys.argv[3]
    field, jobs = "pub", 8
    args = sys.argv[4:]
    while args:
        a = args.pop(0)
        if a == "--field": field = args.pop(0)
        elif a == "--jobs": jobs = int(args.pop(0))
        else: sys.exit(f"unknown argument {a}")
    os.makedirs(outdir, exist_ok=True)
    parts = list(months(frm, until))
    print(f"{len(parts)} partitions, {jobs} at a time", file=sys.stderr, flush=True)
    total = 0
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        for lo, n in pool.map(lambda p: partition(outdir, field, *p), parts):
            if n >= 0:
                total += n
                print(f"{lo}: done, {n} works", file=sys.stderr, flush=True)
            else:
                print(f"{lo}: already present", file=sys.stderr, flush=True)
    print(f"fetched {total} works into {outdir}", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
