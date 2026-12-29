#!/usr/bin/env python3
"""Compares the index of commontraces.org with what is loaded.

    plan.py <index.jsonl> <have.jsonl> <dir>

have.jsonl is the table commontraces, one JSON object per row. Writes to <dir>:
    fetch.jsonl      index lines of the traces to download: new ones, and ones whose file changed
    rows.jsonl       rows to insert into commontraces: those, and ones with a new title, note or feedback
    drop_rows.txt    ids to delete from commontraces: removed on the site, or in rows.jsonl
    drop_traces.txt  ids whose messages and images go too: removed on the site, or in fetch.jsonl
Stops at anything it does not know.
"""
import json
import os
import sys

FIELDS = {"id", "kind", "title", "notes", "outcome", "harness", "model", "steps", "pictures", "bytes",
          "published", "license", "url", "file", "feedback"}


def clean(s):
    """None as an empty string, and half of a surrogate pair, which UTF-8 cannot hold, as U+FFFD."""
    return (s or "").encode("utf-16", "surrogatepass").decode("utf-16", "replace")


def row(r):
    if set(r) != FIELDS:
        sys.exit(f"the fields of the index changed: {sorted(set(r) ^ FIELDS)}")
    if r["license"] != "CC0-1.0" or r["url"] != "https://commontraces.org/item/" + r["id"]:
        sys.exit(f"unexpected license or address: {r}")
    out = {k: clean(r[k]) for k in ("id", "kind", "title", "notes", "outcome", "harness", "model", "file")}
    out.update({k: r[k] for k in ("steps", "pictures", "bytes", "published")})
    out["feedback"] = []
    for f in r["feedback"]:
        if set(f) != {"step", "verdict", "text"}:
            sys.exit(f"the fields of the feedback changed: {sorted(f)}")
        out["feedback"].append({"step": f["step"], "verdict": clean(f["verdict"]), "text": clean(f["text"])})
    return out


def main(index, have, target):
    with open(index, encoding="utf-8") as f:
        lines = [json.loads(line) for line in f]
    with open(have, encoding="utf-8") as f:
        have = {r["id"]: r for r in map(json.loads, f)}
    want = {r["id"]: row(r) for r in lines}
    if len(want) != len(lines):
        sys.exit("the index has an id twice")

    fetch = [r for r in lines if r["id"] not in have or have[r["id"]]["file"] != r["file"]]
    rows = [r for i, r in want.items() if have.get(i) != r]
    gone = [i for i in have if i not in want]

    def write(name, items):
        with open(os.path.join(target, name), "w", encoding="utf-8") as f:
            f.writelines(item + "\n" for item in items)

    write("fetch.jsonl", (json.dumps(r) for r in fetch))
    write("rows.jsonl", (json.dumps(r, ensure_ascii=False) for r in rows))
    write("drop_rows.txt", gone + [r["id"] for r in rows if r["id"] in have])
    write("drop_traces.txt", gone + [r["id"] for r in fetch if r["id"] in have])
    print(f"{len(want)} in the index, {len(have)} loaded: {len(fetch)} to fetch, "
          f"{len(rows) - len(fetch)} with new metadata, {len(gone)} removed", file=sys.stderr)


if __name__ == "__main__":
    main(*sys.argv[1:])
