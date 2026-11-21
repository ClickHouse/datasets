#!/usr/bin/env python3
"""Turn an OsmChange replication diff into JSONEachRow for ClickHouse, nodes only.

    python3 parse_osc.py 000/005/052.osc.gz > rows.jsonl
    python3 parse_osc.py a.osc.gz b.osc.gz ...      # several diffs, one stream

An `.osc` is three kinds of block - create, modify, delete - each holding elements. Only `node`
matters here; ways and relations are skipped, which is most of the file by element count and why
this is worth doing in a streaming parser rather than loading the document.

Two things the format does that the output has to carry:

* A `delete` block gives the identity of the element and nothing else - no lat, no lon, no tags.
  That is not a parsing failure, it is what a deletion is, and the caller fills the position in
  from the node's last known one. `lat` and `lon` come out null here.
* Every element carries its `version`, and within one diff a node can appear more than once. The
  caller reduces on that; this file emits every version it sees, in order, because the history
  table wants all of them.

iterparse with `clear()` is what keeps this to a few megabytes of memory against a 70 MB gzip
that expands to around a gigabyte: without clearing the handled elements, ElementTree keeps the
whole tree and a day's diff will not fit.
"""
import gzip
import json
import sys
import xml.etree.ElementTree as ET

ACTIONS = {"create", "modify", "delete"}


def parse(path, out):
    rows = 0
    with gzip.open(path, "rb") as fh:
        action = None
        # start-end so the enclosing create/modify/delete block is known before its children.
        for event, elem in ET.iterparse(fh, events=("start", "end")):
            tag = elem.tag
            if event == "start":
                if tag in ACTIONS:
                    action = tag
                continue
            if tag in ACTIONS:
                action = None
                elem.clear()
                continue
            if tag != "node":
                # Ways and relations still have to be cleared or they accumulate.
                if tag in ("way", "relation"):
                    elem.clear()
                continue

            a = elem.attrib
            lat = a.get("lat")
            lon = a.get("lon")
            row = {
                "action": action or "modify",
                "id": int(a["id"]),
                "lat": float(lat) if lat is not None else None,
                "lon": float(lon) if lon is not None else None,
                # ClickHouse reads 2026-07-13T10:00:00Z into DateTime with best_effort; the Z is
                # kept rather than stripped so a reader of the file knows it is UTC.
                "timestamp": a.get("timestamp", ""),
                "changeset": int(a.get("changeset", 0) or 0),
                "uid": int(a.get("uid", 0) or 0),
                "user": a.get("user", ""),
                "version": int(a.get("version", 0) or 0),
                "tags": {t.attrib["k"]: t.attrib["v"] for t in elem.findall("tag")},
            }
            out.write(json.dumps(row, ensure_ascii=False))
            out.write("\n")
            rows += 1
            elem.clear()
    return rows


def main():
    if len(sys.argv) < 2:
        sys.exit("usage: parse_osc.py <file.osc.gz> [...]")
    total = 0
    for path in sys.argv[1:]:
        total += parse(path, sys.stdout)
    print(f"parsed {total} node versions from {len(sys.argv) - 1} diff(s)", file=sys.stderr)


if __name__ == "__main__":
    main()
