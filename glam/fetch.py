#!/usr/bin/env python3
"""Fetches a batch of GLAM aggregates and writes them as JSONEachRow on stdout.

A batch rather than one metric at a time because the unit of work has to be bigger than the unit
of insert: there are tens of thousands of (product, channel, metric) combinations, and one INSERT
each would make tens of thousands of parts on a disk that is happiest with tens.

The ledger line for each metric goes to stderr as `metric<TAB>rows`, including the zeros - most
metrics have no GLAM aggregate at all, and remembering which is what stops a rerun asking the same
pointless questions of someone else's public service.

  fetch.py <product> <channel> <metric> [<metric> ...]
"""
import json, sys, time, urllib.error, urllib.request

API = "https://glam.telemetry.mozilla.org/api/v1/data/"
PCT = ["0.1", "1", "5", "25", "50", "75", "95", "99", "99.9"]
COL = ["p0_1", "p1", "p5", "p25", "p50", "p75", "p95", "p99", "p99_9"]

product, channel, metrics = sys.argv[1], sys.argv[2], sys.argv[3:]

def query(metric):
    """One GLAM query. Returns the response list, or [] when GLAM has no aggregate for it.

    GLAM answers 'no documents found' with HTTP 404 for the very large number of metrics it does
    not aggregate, so that is a normal empty answer and not an error. Anything else is retried:
    this is a public service and a 500 or a timeout deserves backing off, not hammering."""
    body = json.dumps({"query": {
        "channel": channel, "probe": metric, "product": product, "os": "*",
        "aggregationLevel": "build_id", "app_id": channel, "ping_type": "metrics"}}).encode()
    for attempt in range(4):
        try:
            req = urllib.request.Request(API, data=body, headers={
                "Content-Type": "application/json",
                "User-Agent": "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"})
            with urllib.request.urlopen(req, timeout=120) as r:
                return json.load(r).get("response", [])
        except urllib.error.HTTPError as e:
            if e.code in (400, 404):
                return []
            if attempt == 3:
                print(f"{metric}: HTTP {e.code}", file=sys.stderr)
                return None
        except Exception as e:
            if attempt == 3:
                print(f"{metric}: {type(e).__name__}", file=sys.stderr)
                return None
        time.sleep(2 ** attempt)
    return None

def hist(d):
    """GLAM gives histograms as {bucket: value}. Buckets are kept as strings because they are not
    always numbers: a timing_distribution buckets by milliseconds, but a boolean or a labeled
    metric buckets by label ('always', 'never'), and assuming float here is what made the first
    run die on a11y_always_underline_links.

    Numeric buckets are sorted numerically - lexical order would put "10" before "9" and make the
    array a bag rather than a distribution. Categorical ones keep GLAM's own order."""
    if not d:
        return [], []
    items = list(d.items())
    try:
        items.sort(key=lambda kv: float(kv[0]))
    except (TypeError, ValueError):
        pass
    buckets, values = [], []
    for k, v in items:
        try:
            values.append(float(v))
        except (TypeError, ValueError):
            continue
        buckets.append(str(k))
    return buckets, values

out = sys.stdout
for metric in metrics:
    resp = query(metric)
    if resp is None:
        print(f"{metric}\t-1", file=sys.stderr)   # a real failure, so it is not marked done
        continue
    n = 0
    for r in resp:
        hb, hd = hist(r.get("histogram"))
        nb, nc = hist(r.get("non_norm_histogram"))
        pc, npc = r.get("percentiles") or {}, r.get("non_norm_percentiles") or {}
        row = {
            "product": product, "channel": channel,
            "metric": r.get("metric") or metric,
            "metric_key": r.get("metric_key") or "",
            "metric_type": r.get("metric_type") or "",
            "os": r.get("os") or "*",
            "ping_type": r.get("ping_type") or "metrics",
            "app_id": channel,
            "version": int(r.get("version") or 0),
            "build_id": str(r.get("build_id") or ""),
            # GLAM sends an ISO timestamp with an offset; ClickHouse wants it without the T.
            "build_date": (r.get("build_date") or "")[:19].replace("T", " "),
            "revision": r.get("revision") or "",
            "client_agg_type": r.get("client_agg_type") or "",
            "total_users": int(r.get("total_users") or 0),
            "sample_count": int(r.get("sample_count") or 0),
            # As an array of [bucket, value] pairs, not as "histogram.bucket"/"histogram.density".
            # A Nested column declared through ATTACH TABLE stays one Array(Tuple(...)) instead of
            # being flattened into subcolumns, so the dotted names match nothing, and JSONEachRow
            # drops unknown fields without complaining - every histogram arrived empty.
            "histogram": [{"bucket": b, "density": v} for b, v in zip(hb, hd)],
            "non_norm_histogram": [{"bucket": b, "count": v} for b, v in zip(nb, nc)],
        }
        def num(x):
            try:
                return float(x)
            except (TypeError, ValueError):
                return None
        for p, c in zip(PCT, COL):
            row[c] = num(pc.get(p))
            row["nn_" + c] = num(npc.get(p))
        out.write(json.dumps(row) + "\n")
        n += 1
    print(f"{metric}\t{n}", file=sys.stderr)
