#!/usr/bin/env python3
"""Read CRAN's `src/contrib/PACKAGES` index into rows and a download manifest.

    parse_packages.py PACKAGES --rows packages.jsonl --manifest manifest.tsv

PACKAGES is Debian Control Format: `Field: value`, continuation lines indented, records
separated by a blank line. R's own installer reads this file to decide what to download, so it
is the authoritative list of what CRAN currently offers - not a web page, not an API.

Two details that bite:

* A continuation line is folded with a single space, and the fold can land mid-token. CRAN wraps
  `Suggests:` at column 72, so `testthat\\n        (>= 3.0.0)` has to come back as
  `testthat (>= 3.0.0)` and not `testthat(>= 3.0.0)`.
* `Path:` appears on a handful of entries and names a subdirectory of src/contrib the tarball
  actually lives in. Ignore it and those packages 404.
"""
import argparse
import json
import re


def records(text):
    rec = {}
    key = None
    for line in text.split("\n"):
        if not line.strip():
            if rec:
                yield rec
                rec, key = {}, None
            continue
        if line[0] in " \t":
            if key:
                rec[key] = rec[key] + " " + line.strip()
            continue
        k, _, v = line.partition(":")
        key = k.strip()
        rec[key] = v.strip()
    if rec:
        yield rec


def dep_list(value):
    """`shiny (>= 1.9.0), DT, ggplot2` -> ['shiny (>= 1.9.0)', 'DT', 'ggplot2'].

    Split on commas that are not inside parentheses - a version constraint never contains one,
    but splitting naively on ',' would still be wrong the day one does.
    """
    out, depth, cur = [], 0, []
    for ch in value:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth = max(0, depth - 1)
        if ch == "," and depth == 0:
            out.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    if cur:
        out.append("".join(cur).strip())
    return [d for d in out if d]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("packages")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    a = ap.parse_args()

    text = open(a.packages, encoding="utf-8", errors="replace").read()
    n = dup = 0
    # THE INDEX LISTS FIFTEEN PACKAGES TWICE.
    #
    # The recommended packages - MASS, Matrix, boot, class, cluster, codetools, foreign,
    # KernSmooth, lattice, mgcv, nlme, nnet, rpart, spatial, survival - appear once in the plain
    # src/contrib listing and once more with `Path: <R version>/Recommended`, at the same
    # version. Both URLs exist and serve byte-identical tarballs; the second is where R's
    # installer looks when it wants the copy matched to an R release.
    #
    # Taking the index at face value fetched those fifteen twice, which doubled their lines and
    # left line_number non-contiguous within their files - caught by the monitor, not by the
    # loader. First occurrence wins, which is the plain src/contrib one.
    seen = set()
    with open(a.rows, "w", encoding="utf-8") as rows, open(a.manifest, "w", encoding="utf-8") as man:
        for rec in records(text):
            name = rec.get("Package", "")
            version = rec.get("Version", "")
            if not name or not version:
                continue
            if name in seen:
                dup += 1
                continue
            seen.add(name)
            published = rec.get("Published", "")
            # '2026-05-27 07:50:09 UTC' -> what DateTime's best_effort parser wants.
            published = re.sub(r"\s+UTC$", "", published)
            rows.write(json.dumps({
                "package": name,
                "version": version,
                "published": published,
                "license": rec.get("License", ""),
                "needs_compilation": 1 if rec.get("NeedsCompilation", "").lower() == "yes" else 0,
                "priority": rec.get("Priority", ""),
                "depends": dep_list(rec.get("Depends", "")),
                "imports": dep_list(rec.get("Imports", "")),
                "suggests": dep_list(rec.get("Suggests", "")),
                "linking_to": dep_list(rec.get("LinkingTo", "")),
                "enhances": dep_list(rec.get("Enhances", "")),
                "md5sum": rec.get("MD5sum", ""),
                "files": 0, "text_files": 0, "lines": 0, "bytes": 0,
            }, ensure_ascii=False, separators=(",", ":")) + "\n")
            man.write("%s\t%s\t%s\n" % (name, version, rec.get("Path", "")))
            n += 1
    print("%d packages%s" % (n, (", %d duplicate listing(s) ignored" % dup) if dup else ""))


if __name__ == "__main__":
    main()
