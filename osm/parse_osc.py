#!/usr/bin/env python3
"""Turn an OsmChange replication diff into JSONEachRow for ClickHouse.

    python3 parse_osc.py 000/005/052.osc.gz > nodes.jsonl
    python3 parse_osc.py --ways ways.jsonl --relations relations.jsonl a.osc.gz b.osc.gz ...

An `.osc` is three kinds of block - create, modify, delete - each holding elements. Nodes go to
stdout, as they always have. Ways and relations are written to the files named by --ways and
--relations, in the same pass, and skipped when those are not given.

A way row carries `nodes`, its node ids in order. A relation row carries its members as three
parallel arrays - `member_types`, `member_refs`, `member_roles` - which the caller zips into
tuples; parallel arrays are the one shape JSONEachRow reads without any format settings.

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


def common(elem, action):
    a = elem.attrib
    return {
        "action": action or "modify",
        "id": int(a["id"]),
        "timestamp": a.get("timestamp", ""),
        "changeset": int(a.get("changeset", 0) or 0),
        "uid": int(a.get("uid", 0) or 0),
        "user": a.get("user", ""),
        "version": int(a.get("version", 0) or 0),
        "tags": {t.attrib["k"]: t.attrib["v"] for t in elem.findall("tag")},
    }


def write(out, row):
    out.write(json.dumps(row, ensure_ascii=False))
    out.write("\n")


def parse(path, out, ways=None, relations=None):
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
            if tag == "way":
                if ways is not None:
                    row = common(elem, action)
                    # A deletion has no <nd> children, so its node list is empty.
                    row["nodes"] = [int(nd.attrib["ref"]) for nd in elem.findall("nd")]
                    write(ways, row)
                # Cleared either way, or they accumulate.
                elem.clear()
                continue
            if tag == "relation":
                if relations is not None:
                    row = common(elem, action)
                    members = elem.findall("member")
                    row["member_types"] = [m.attrib.get("type", "") for m in members]
                    row["member_refs"] = [int(m.attrib["ref"]) for m in members]
                    row["member_roles"] = [m.attrib.get("role", "") for m in members]
                    write(relations, row)
                elem.clear()
                continue
            if tag != "node":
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
    args = sys.argv[1:]
    outputs = {"--ways": None, "--relations": None}
    while args and args[0] in outputs:
        if len(args) < 2:
            sys.exit(f"{args[0]} needs a file name")
        outputs[args[0]] = open(args[1], "w", encoding="utf-8")
        args = args[2:]
    if not args:
        sys.exit("usage: parse_osc.py [--ways FILE] [--relations FILE] <file.osc.gz> [...]")
    total = 0
    for path in args:
        total += parse(path, sys.stdout, outputs["--ways"], outputs["--relations"])
    for f in outputs.values():
        if f is not None:
            f.close()
    print(f"parsed {total} node versions from {len(args)} diff(s)", file=sys.stderr)


if __name__ == "__main__":
    main()
