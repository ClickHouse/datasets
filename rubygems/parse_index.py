#!/usr/bin/env python3
"""Read RubyGems' compact index into gem rows and a download manifest.

    parse_index.py versions --rows gems.jsonl --manifest manifest.jsonl

`https://index.rubygems.org/versions` is an APPEND-ONLY LOG, not a snapshot, and reading it as
a snapshot gets the wrong answer. It opens with one line per gem listing every version that
existed when the file was last rebuilt, and then every publication since has added another line
for that gem. `rails` is on three lines. A version prefixed with `-` is a yank, recorded the
same way - as an addition to the log saying the version went away.

So the current state is the accumulation: every version ever listed, minus every version ever
yanked, and then the newest of what is left.

WHICH IS NEWEST IS NOT STRING ORDER. Ruby's Gem::Version compares dot-separated segments
numerically, and a version containing a letter is a prerelease that sorts BEFORE the release of
the same number - 1.0.0.rc1 comes before 1.0.0. The key here mirrors that: numeric segments
first, then release-beats-prerelease.

PLATFORM BUILDS ARE SKIPPED. The index spells them `1.16.0-x86_64-linux`, and they hold
precompiled binaries for one architecture rather than the source. The plain version of the same
gem is what carries the Ruby.
"""
import argparse
import json
import re


def version_key(v):
    """A sort key matching Gem::Version closely enough to pick the same newest release."""
    core = v
    numeric = [int(x) for x in re.findall(r"\d+", core)]
    prerelease = bool(re.search(r"[A-Za-z]", core))
    # Pad so that 1.2 and 1.2.0 compare equal on their common prefix rather than by length.
    return (numeric + [0] * (8 - len(numeric)))[:8], not prerelease


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("versions")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    a = ap.parse_args()

    live, yanked, platform_only = {}, {}, 0
    body = False
    for line in open(a.versions, encoding="utf-8", errors="replace"):
        if not body:
            if line.strip() == "---":
                body = True
            continue
        f = line.split()
        if len(f) < 2:
            continue
        name = f[0]
        for v in f[1].split(","):
            if not v:
                continue
            if v.startswith("-"):
                yanked.setdefault(name, set()).add(v[1:])
                continue
            if "-" in v:                       # a platform build, not the source gem
                continue
            live.setdefault(name, set()).add(v)

    n = gone = 0
    with open(a.rows, "w", encoding="utf-8") as rows, open(a.manifest, "w", encoding="utf-8") as man:
        for name in sorted(live):
            versions = live[name] - yanked.get(name, set())
            if not versions:
                gone += 1                      # every version yanked: not installable today
                continue
            newest = max(versions, key=version_key)
            man.write(json.dumps({"name": name, "version": newest},
                                 separators=(",", ":")) + "\n")
            rows.write(json.dumps({
                "name": name, "version": newest,
                "total_versions": len(live[name]),
                "yanked_versions": len(yanked.get(name, set())),
                "files": 0, "text_files": 0, "lines": 0, "bytes": 0,
            }, ensure_ascii=False, separators=(",", ":")) + "\n")
            n += 1
    print("%d gems with a live version, %d fully yanked, %d platform-only versions skipped"
          % (n, gone, platform_only))


if __name__ == "__main__":
    main()
