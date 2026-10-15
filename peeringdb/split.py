#!/usr/bin/env python3
"""Split one PeeringDB dump into one JSONL file per entity.

The dumps are a single ~110 MB JSON object holding every table at once:

    {"net": {"data": [ ... ]}, "ix": {"data": [ ... ]}, ...}

Reading that object once in Python and writing one line per record is far cheaper than asking
ClickHouse to extract twelve arrays out of the same 110 MB string, which would re-parse the whole
dump once per table.

`poc` is deliberately not written. It is PeeringDB's table of *people* - names, email addresses
and phone numbers of named individuals at each network - and it has no place in a public analytic
copy. Everything else here is about organisations, facilities and exchanges.

    split.py <dump.json> <outdir>
"""
import json, sys, os

ENTITIES = ["net", "org", "fac", "ix", "ixlan", "ixpfx", "ixfac",
            "netfac", "netixlan", "carrier", "carrierfac", "campus"]

def main(src, outdir):
    with open(src) as f:
        dump = json.load(f)
    os.makedirs(outdir, exist_ok=True)
    counts = {}
    for name in ENTITIES:
        section = dump.get(name) or {}
        rows = section.get("data", []) if isinstance(section, dict) else section
        path = os.path.join(outdir, name + ".jsonl")
        with open(path + ".part", "w") as out:
            for row in rows:
                out.write(json.dumps(row, separators=(",", ":")) + "\n")
        # Rename only once the file is complete: a loader that globs this directory must never
        # see a half-written file, and the fastest way to guarantee that is to not have one.
        os.replace(path + ".part", path)
        counts[name] = len(rows)
    print(" ".join(f"{k}={v}" for k, v in counts.items()))

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
