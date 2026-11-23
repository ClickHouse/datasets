#!/usr/bin/env python3
"""Pick each Go module package's newest release out of the deps.dev export.

    parse_index.py versions.csv.gz --rows packages.jsonl --manifest manifest.jsonl

The input is one row per package version - about 60 million of them across 4,602,823
packages - carrying deps.dev's own `ordinal`, which is its resolution of version precedence.
For Go that covers pseudo-versions - `v0.0.0-20190404164418-38d8ce5564a5`, a commit date and
hash for a module that was never tagged - as well as ordinary semver.

`is_release` is deps.dev's flag for "not a prerelease". A package whose every version is a
prerelease - and there are many, published once and abandoned - still gets its newest, by
ordinal, rather than being dropped.

This is deliberately streaming and keyed on one value per package: the whole export does not
fit comfortably in memory at Go's size, so only the current best row per name is kept.
"""
import argparse
import gzip
import json
import sys

import csv
# PyPI's `summary` and npm's `description` can be enormous - a project that pasted its whole
# README into the field. Python's csv module refuses a field over 131,072 characters by
# default and raises mid-stream, which is how pypi's first parse died after a 70-minute
# export. The columns are truncated when written out; this only has to let them be read.
csv.field_size_limit(1 << 31)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("export")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    a = ap.parse_args()

    # name -> (is_release, ordinal, row), plus a count of versions seen.
    best = {}
    counts = {}
    total = 0
    opener = gzip.open if a.export.endswith(".gz") else open
    with opener(a.export, "rt", encoding="utf-8", newline="") as fh:
        for row in csv.DictReader(fh):
            name = row.get("name")
            if not name:
                continue
            total += 1
            counts[name] = counts.get(name, 0) + 1
            try:
                ordinal = int(row.get("ordinal") or 0)
            except ValueError:
                ordinal = 0
            # A release always beats a prerelease; among equals, the higher ordinal wins.
            key = (str(row.get("is_release")).lower() == "true", ordinal)
            cur = best.get(name)
            if cur is None or key > cur[0]:
                best[name] = (key, row)
    print("%d version rows across %d packages" % (total, len(best)), file=sys.stderr)

    prerelease_only = 0
    with open(a.rows, "w", encoding="utf-8") as rows, \
         open(a.manifest, "w", encoding="utf-8") as man:
        for name in sorted(best):
            (is_release, _), row = best[name]
            if not is_release:
                prerelease_only += 1
            rows.write(json.dumps({
                "name": name,
                "version": row.get("version") or "",
                "total_versions": counts[name],
                "description": (row.get("description") or "")[:1000],
                "license": (row.get("licenses") or "")[:200],
                "deprecated": (row.get("deprecated") or "")[:500],
                "published_at": int(row.get("published_at") or 0),
            }, ensure_ascii=False) + "\n")
            man.write(json.dumps({"name": name, "version": row.get("version") or ""}) + "\n")
    print("%d packages; %d have nothing but prereleases" % (len(best), prerelease_only),
          file=sys.stderr)


if __name__ == "__main__":
    main()
