#!/usr/bin/env python3
"""Pick each PyPI project's newest sdist out of the BigQuery export.

    parse_index.py export.csv.gz --names simple.json --rows projects.jsonl --manifest man.jsonl

The input is one row per source distribution ever uploaded - 10.2 million of them across
1,015,807 projects. The output is one row per project: the newest version, by PEP 440.

PEP 440 is why this is Python and not SQL. It is not semver and it is not a tuple of
integers:

    1.10    is above  1.9          (numeric, not lexicographic)
    2.0rc1  is below  2.0          (a pre-release sorts before its own release)
    1.0.post1 is above 1.0         (a post-release sorts after)
    1.0.dev1  is below 1.0rc1      (dev before pre before final before post)
    1!1.0   is above  99.0         (an epoch overrides everything)

`packaging.version.Version` implements all of it. Versions it refuses - and PyPI does hold a
few thousand legacy ones that predate the standard - are not discarded; they are ordered after
every valid version only if the project has nothing else, so a project whose only releases are
non-conforming still gets its newest-by-upload-time rather than vanishing.

PRE-RELEASES ARE EXCLUDED unless that is all a project has. `pip install foo` will not give you
2.0rc1 while 1.9 exists, and this dataset is meant to be the code pip would install. A project
whose only releases are pre-releases - plenty of abandoned ones - still gets its newest.

The project NAMES are cross-checked against PyPI's own simple index. The BigQuery table is a
mirror maintained by a third party and a mirror can go stale; comparing the two is how a load
finds out, rather than quietly shipping last month's PyPI.
"""
import argparse
import gzip
import json
import sys
from collections import defaultdict

import csv
# PyPI's `summary` and npm's `description` can be enormous - a project that pasted its whole
# README into the field. Python's csv module refuses a field over 131,072 characters by
# default and raises mid-stream, which is how pypi's first parse died after a 70-minute
# export. The columns are truncated when written out; this only has to let them be read.
csv.field_size_limit(1 << 31)

try:
    from packaging.version import Version, InvalidVersion
except ImportError:  # pragma: no cover
    print("pip install packaging", file=sys.stderr)
    raise


def normalise(name):
    """PEP 503 normalisation: the form PyPI's simple index uses as a key."""
    out = []
    prev_sep = False
    for ch in name.lower():
        if ch in "-_.":
            prev_sep = True
        else:
            if prev_sep and out:
                out.append("-")
            prev_sep = False
            out.append(ch)
    return "".join(out)


def pick(rows):
    """The sdist pip would install: newest final release, else newest pre-release."""
    parsed, unparsed = [], []
    for r in rows:
        try:
            parsed.append((Version(r["version"]), r))
        except InvalidVersion:
            unparsed.append(r)
    finals = [(v, r) for v, r in parsed if not (v.is_prerelease or v.is_devrelease)]
    pool = finals or parsed
    if pool:
        return max(pool, key=lambda vr: vr[0])[1]
    # Nothing PEP 440 could read. Fall back to the most recently uploaded.
    return max(unparsed, key=lambda r: int(r["upload_time"] or 0))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("export", help="gzipped CSV from the BigQuery extract")
    ap.add_argument("--names", help="pypi.org/simple/ JSON, for the cross-check")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    a = ap.parse_args()

    by_project = defaultdict(list)
    opener = gzip.open if a.export.endswith(".gz") else open
    with opener(a.export, "rt", encoding="utf-8", newline="") as fh:
        for row in csv.DictReader(fh):
            if row.get("name"):
                by_project[row["name"]].append(row)
    print("%d sdist rows across %d projects"
          % (sum(len(v) for v in by_project.values()), len(by_project)), file=sys.stderr)

    if a.names:
        with open(a.names, encoding="utf-8") as fh:
            live = {normalise(p["name"]) for p in json.load(fh)["projects"]}
        have = {normalise(n) for n in by_project}
        missing = live - have           # on PyPI, absent from the export
        extra = have - live             # in the export, gone from PyPI
        print("cross-check against pypi.org/simple: %d projects live, %d in the export, "
              "%d live projects the export does not have, %d the export has and PyPI does not"
              % (len(live), len(have), len(missing), len(extra)), file=sys.stderr)
        # Not fatal here - most of `missing` is projects that only ever shipped wheels, which
        # have no sdist and so no source to read. lib.sh is what decides whether the gap is
        # too wide to load.

    rows = open(a.rows, "w", encoding="utf-8")
    man = open(a.manifest, "w", encoding="utf-8")
    prerelease_only = 0
    for name in sorted(by_project):
        best = pick(by_project[name])
        try:
            v = Version(best["version"])
            if v.is_prerelease or v.is_devrelease:
                prerelease_only += 1
        except InvalidVersion:
            pass
        rows.write(json.dumps({
            "name": name,
            "version": best["version"],
            "filename": best["filename"],
            "size": int(best["size"] or 0),
            "upload_time": int(best["upload_time"] or 0),
            "total_versions": len({r["version"] for r in by_project[name]}),
            "requires_python": best.get("requires_python") or "",
            "license": (best.get("license") or "")[:200],
            "summary": (best.get("summary") or "")[:1000],
            "home_page": best.get("home_page") or "",
            "author": best.get("author") or "",
        }, ensure_ascii=False) + "\n")
        man.write(json.dumps({"name": name, "version": best["version"],
                              "path": best["path"], "size": int(best["size"] or 0)}) + "\n")
    rows.close()
    man.close()
    print("%d projects; %d have nothing but pre-releases" % (len(by_project), prerelease_only),
          file=sys.stderr)


if __name__ == "__main__":
    main()
