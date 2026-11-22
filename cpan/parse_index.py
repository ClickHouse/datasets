#!/usr/bin/env python3
"""Read CPAN's 02packages index into distribution rows and a download manifest.

    parse_index.py 02packages.details.txt --rows dists.jsonl --manifest manifest.jsonl

The index is keyed by module - one line per module, each naming the archive it lives in - and
what this dataset wants is the other way round. Collapsing by archive path gives the
distributions, with the modules each one provides gathered up.

The header is RFC822-ish and ends at the first blank line; everything after it is
`<module> <version> <AUTHOR-path>` in columns.
"""
import argparse
import json
import re

SUFFIX = re.compile(r"\.(tar\.gz|tgz|tar\.bz2|tar\.xz|zip)$")
# `Dist-Name-1.23`, `Dist-Name-v2.0.1`, `Dist-Name-0.04-TRIAL`. The version has to start with a
# digit or a v, or every distribution whose name ends in a word after a dash loses that word.
NAMEVER = re.compile(r"^(.+?)-(v?[0-9][^-]*(?:-[A-Za-z]+[0-9]*)?)$")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("index")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    a = ap.parse_args()

    modules = {}
    body = False
    for line in open(a.index, encoding="utf-8", errors="replace"):
        if not body:
            if not line.strip():
                body = True
            continue
        f = line.split()
        if len(f) < 3:
            continue
        modules.setdefault(f[2], []).append(f[0])

    n = unparsed = 0
    with open(a.rows, "w", encoding="utf-8") as rows, open(a.manifest, "w", encoding="utf-8") as man:
        for path, mods in sorted(modules.items()):
            base = SUFFIX.sub("", path.rsplit("/", 1)[-1])
            m = NAMEVER.match(base)
            if m:
                dist, version = m.group(1), m.group(2)
            else:
                dist, version = base, ""          # kept, not guessed at and not dropped
                unparsed += 1
            # authors/id/C/CE/CEEJAY/... - the PAUSE id is the third component.
            parts = path.split("/")
            author = parts[2] if len(parts) > 3 else ""
            man.write(json.dumps({"distribution": dist, "version": version, "path": path},
                                 separators=(",", ":")) + "\n")
            rows.write(json.dumps({
                "distribution": dist, "version": version, "author": author, "path": path,
                "modules": sorted(mods), "files": 0, "text_files": 0, "lines": 0, "bytes": 0,
            }, ensure_ascii=False, separators=(",", ":")) + "\n")
            n += 1
    print("%d distributions%s" % (n, ", %d with no parseable version" % unparsed if unparsed else ""))


if __name__ == "__main__":
    main()
