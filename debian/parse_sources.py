#!/usr/bin/env python3
"""Read Debian's `Sources` indexes into package rows and a download manifest.

    parse_sources.py --rows packages.jsonl --manifest manifest.jsonl main:Sources contrib:Sources ...

Each argument is `<component>:<path to an uncompressed Sources file>`. The format is the same
Debian Control Format as everything else in the archive: `Field: value`, continuation lines
indented, records separated by a blank line - but with two wrinkles that matter.

`Files:` is a multi-line field whose every line is `<md5> <size> <name>`, and it is the only
place the archive says what a source package is made of. `Directory:` is where under `pool/`
those files live. Together they are the download list.

The rest is parsed because it is free - the index is already in memory - and because
`Build-Depends` and `Binary` are the two fields that connect a source package to everything
else: what it needs to build and what it produces.
"""
import argparse
import json
import re


def records(text):
    rec, key = {}, None
    for line in text.split("\n"):
        if not line.strip():
            if rec:
                yield rec
                rec, key = {}, None
            continue
        if line[0] in " \t":
            if key:
                # Multi-line fields keep their newlines; one-line fields are folded with a
                # space. Files: and Package-List: are tables and would be destroyed by folding.
                rec[key] = rec[key] + "\n" + line.strip() if key in MULTILINE else \
                    (rec[key] + " " + line.strip()).strip()
            continue
        k, _, v = line.partition(":")
        # Field names are case-insensitive, and the indexes of the 1990s use that; one
        # spelling per field, the modern one, for the fields this reads.
        key = CANONICAL.get(k.strip().lower(), k.strip())
        rec[key] = v.strip()
    if rec:
        yield rec


def decode(raw):
    """UTF-8 line by line, Latin-1 for a line that is not: the old indexes predate UTF-8."""
    out = []
    for line in raw.split(b"\n"):
        try:
            out.append(line.decode("utf-8"))
        except UnicodeDecodeError:
            out.append(line.decode("latin-1"))
    return "\n".join(out)


MULTILINE = {"Files", "Checksums-Sha256", "Checksums-Sha1", "Package-List"}
CANONICAL = {k.lower(): k for k in MULTILINE | {
    "Package", "Version", "Directory", "Format", "Section", "Priority", "Maintainer", "Uploaders",
    "Homepage", "Vcs-Browser", "Vcs-Git", "Standards-Version", "Architecture", "Binary",
    "Build-Depends", "Build-Depends-Indep", "Testsuite"}}


def comma_list(value):
    """Split a Debian relationship field on top-level commas, keeping every qualifier.

    `libssl-dev (>= 3.0) [!hurd-any] <!nocheck>` is one dependency and has to stay one string;
    the brackets say which architectures and the angle brackets which build profiles, and a
    parser that drops them has thrown away the reason the field is interesting.
    """
    out, depth, cur = [], 0, []
    for ch in value:
        if ch in "([<":
            depth += 1
        elif ch in ")]>":
            depth = max(0, depth - 1)
        if ch == "," and depth == 0:
            out.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    if cur:
        out.append("".join(cur).strip())
    return [x for x in out if x]


def classify(name):
    """Which kind of tarball this is, and how to graft it into one source tree.

    -> (archive, strip, prefix) or None to ignore the file.

    A `3.0 (quilt)` source package unpacks to the upstream tree with debian/ laid on top, and
    extra `.orig-<component>` tarballs unpack into a subdirectory named after the component.
    Reproducing that here means the paths in debian_files are the paths you would see after
    `dpkg-source -x`, which is the only layout anyone can check against.
    """
    if name.endswith((".dsc", ".asc", ".sig")):
        return None
    m = re.search(r"\.orig-([A-Za-z0-9.+~-]+)\.tar\.", name)
    if m:
        return "upstream-" + m.group(1), 1, m.group(1) + "/"
    if ".orig.tar." in name:
        return "upstream", 1, ""
    if ".debian.tar." in name:
        return "debian", 0, ""          # already rooted at debian/
    if name.endswith(".diff.gz"):
        return "diff", 0, ""            # a patch, stored as the one text file it is
    if ".tar." in name:
        return "native", 1, ""
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sources", nargs="+", help="<component>:<path>")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    a = ap.parse_args()

    n = skipped = 0
    seen = set()
    with open(a.rows, "w", encoding="utf-8") as rows, open(a.manifest, "w", encoding="utf-8") as man:
        for spec in a.sources:
            component, _, path = spec.partition(":")
            text = decode(open(path, "rb").read())
            for rec in records(text):
                name, version = rec.get("Package", ""), rec.get("Version", "")
                directory = rec.get("Directory", "")
                if not (name and version and directory):
                    continue
                # ONE (package, version) ONCE. buzz has ddd 1.4d-2 in main and in contrib, and
                # loading it twice doubles its files and lines. The first component listed wins,
                # which is main.
                if (name, version) in seen:
                    continue
                seen.add((name, version))
                archives, total = [], 0
                for line in rec.get("Files", "").split("\n"):
                    f = line.split()
                    if len(f) < 3:
                        continue
                    size, fn = int(f[1]), f[2]
                    total += size
                    kind = classify(fn)
                    if kind:
                        archives.append({"name": fn, "archive": kind[0],
                                         "strip": kind[1], "prefix": kind[2], "size": size})
                if not archives:
                    skipped += 1
                    continue
                man.write(json.dumps({"package": name, "version": version,
                                      "directory": directory, "archives": archives},
                                     separators=(",", ":")) + "\n")
                rows.write(json.dumps({
                    "package": name, "version": version, "component": component,
                    "format": rec.get("Format", ""), "section": rec.get("Section", ""),
                    "priority": rec.get("Priority", ""), "maintainer": rec.get("Maintainer", ""),
                    "uploaders": comma_list(rec.get("Uploaders", "")),
                    "homepage": rec.get("Homepage", ""),
                    "vcs_browser": rec.get("Vcs-Browser", ""), "vcs_git": rec.get("Vcs-Git", ""),
                    "standards_version": rec.get("Standards-Version", ""),
                    "architecture": rec.get("Architecture", "").split(),
                    "binary": comma_list(rec.get("Binary", "")),
                    "build_depends": comma_list(rec.get("Build-Depends", "")),
                    "build_depends_indep": comma_list(rec.get("Build-Depends-Indep", "")),
                    "testsuite": comma_list(rec.get("Testsuite", "")),
                    "directory": directory, "archive_bytes": total,
                    "files": 0, "text_files": 0, "lines": 0, "bytes": 0,
                }, ensure_ascii=False, separators=(",", ":")) + "\n")
                n += 1
    print("%d source packages%s" % (n, ", %d with no source files" % skipped if skipped else ""))


if __name__ == "__main__":
    main()
