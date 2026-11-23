#!/usr/bin/env python3
"""Turn the Gentoo portage snapshot into rows.

    build.py --snapshot gentoo-latest.tar.xz --out <dir>

Writes packages.jsonl, ebuilds.jsonl, files.jsonl, lines.jsonl.

One 50 MB .tar.xz holds the whole tree: 19,474 packages in 174 categories, 33,601 ebuilds,
133,609 files. Gentoo publishes it daily at distfiles.gentoo.org/snapshots/ precisely so that
nobody has to rsync the tree to read it, which is why this dataset does not touch the rsync
mirrors at all.

An ebuild is bash, not a data format, so everything read out of one is BEST EFFORT. The flat
`NAME="value"` assignments at the top are reliable because the format requires them to be -
the package manager sources the file in a restricted environment and reads the variables back
- but a value can interpolate `${PV}`, span lines, or be assembled conditionally, and nothing
here executes bash to find out. Fields that could not be read flatly come back empty rather
than guessed at.
"""
import argparse
import json
import lzma
import os
import re
import sys
import tarfile
import xml.etree.ElementTree as ET
from collections import defaultdict
import importlib.util

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

MAX_BYTES = int(os.environ.get("GENTOO_MAX_FILE_BYTES", str(1 << 20)))

# `NAME="value"` or `NAME='value'` at the start of a line, value not crossing a line.
ASSIGN = re.compile(r'^([A-Z_][A-Z0-9_]*)=(?:"([^"]*)"|\'([^\']*)\'|(\S*))\s*$', re.M)
INHERIT = re.compile(r'^inherit\s+(.+)$', re.M)

# A version is everything after the last `-` that starts with a digit, plus any `-rN`.
# sys-devel/gcc-13.2.1_p20240210-r1.ebuild -> 13.2.1_p20240210-r1
VERSION = re.compile(r'^(?P<pkg>.+?)-(?P<ver>[0-9][^-]*(?:-r[0-9]+)?)$')


def split_version(stem):
    m = VERSION.match(stem)
    if not m:
        return stem, ""
    # A `-rN` that is not the revision (part of the version proper) is rare enough to ignore;
    # re-match greedily so `foo-1.2-r3` keeps the revision with the version.
    pkg, ver = m.group("pkg"), m.group("ver")
    tail = re.match(r'^(.+)-(r[0-9]+)$', pkg)
    if tail and re.match(r'^[0-9]', ver or ""):
        pass
    return pkg, ver


def parse_ebuild(text):
    out = {k: "" for k in ("EAPI", "SLOT", "KEYWORDS", "LICENSE", "DESCRIPTION", "HOMEPAGE", "IUSE")}
    for m in ASSIGN.finditer(text):
        name = m.group(1)
        if name in out:
            out[name] = (m.group(2) or m.group(3) or m.group(4) or "").strip()
    eclasses = []
    for m in INHERIT.finditer(text):
        eclasses.extend(w for w in m.group(1).split() if not w.startswith("$"))
    out["inherit"] = eclasses
    return out


def parse_metadata(blob):
    """maintainers and upstream remote-ids out of metadata.xml."""
    try:
        root = ET.fromstring(blob)
    except ET.ParseError:
        return [], [], []
    emails, types, remotes = [], [], []
    for m in root.findall("maintainer"):
        e = m.findtext("email")
        if e:
            emails.append(e.strip())
            types.append((m.get("type") or "").strip())
    for u in root.findall("upstream"):
        for r in u.findall("remote-id"):
            if r.text:
                remotes.append("%s:%s" % (r.get("type") or "", r.text.strip()))
    return emails, types, remotes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--snapshot", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)

    ebuilds = []
    metadata = {}
    pkg_lines = defaultdict(int)
    n_files = 0

    files_fh = open(os.path.join(a.out, "files.jsonl"), "w", encoding="utf-8")
    lines_fh = open(os.path.join(a.out, "lines.jsonl"), "w", encoding="utf-8")

    with open(a.snapshot, "rb") as raw:
        wrapper = package_lines.Wrapper(1)
        for name, size, data in package_lines.members(
                lzma.LZMAFile(raw), MAX_BYTES, allow_zip=False):
            path = wrapper(name)
            if not path or path.endswith("/"):
                continue
            n_files += 1
            row = {"path": path, "size": int(size),
                   "language": package_lines.language_of(path), "lines": 0, "skipped": ""}
            text = None
            if data is None:
                row["skipped"] = "too_large"
            elif b"\x00" in data:
                row["skipped"] = "binary"
            else:
                try:
                    text = data.decode("utf-8")
                except UnicodeDecodeError:
                    row["skipped"] = "not_utf8"
                else:
                    parts = text.replace("\r\n", "\n").split("\n")
                    if parts and parts[-1] == "":
                        parts.pop()
                    for i, line in enumerate(parts, 1):
                        lines_fh.write(json.dumps(
                            {"path": path, "line_number": i, "line": line},
                            ensure_ascii=False, separators=(",", ":")) + "\n")
                    row["lines"] = len(parts)
            files_fh.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")

            seg = path.split("/")
            if text is not None and len(seg) == 3 and seg[2].endswith(".ebuild"):
                cat, pkg = seg[0], seg[1]
                _, version = split_version(seg[2][:-len(".ebuild")])
                e = parse_ebuild(text)
                kw = e["KEYWORDS"].split()
                ebuilds.append({
                    "category": cat, "package": pkg, "version": version,
                    "eapi": e["EAPI"], "slot": e["SLOT"],
                    "keywords": kw,
                    "stable_arches": [k for k in kw if not k.startswith(("~", "-"))],
                    "testing_arches": [k[1:] for k in kw if k.startswith("~")],
                    "licenses": [w for w in e["LICENSE"].split()
                                 if w not in ("(", ")", "||", "&&")],
                    "inherit": e["inherit"],
                    "iuse": [w.lstrip("+-") for w in e["IUSE"].split()],
                    "description": e["DESCRIPTION"],
                    "homepage": e["HOMEPAGE"],
                    "path": path,
                    "lines": row["lines"],
                })
                pkg_lines[(cat, pkg)] += row["lines"]
            elif data is not None and len(seg) == 3 and seg[2] == "metadata.xml":
                metadata[(seg[0], seg[1])] = parse_metadata(data)

    files_fh.close()
    lines_fh.close()

    with open(os.path.join(a.out, "ebuilds.jsonl"), "w", encoding="utf-8") as fh:
        for e in ebuilds:
            fh.write(json.dumps(e, ensure_ascii=False) + "\n")

    by_pkg = defaultdict(list)
    for e in ebuilds:
        by_pkg[(e["category"], e["package"])].append(e)

    with open(os.path.join(a.out, "packages.jsonl"), "w", encoding="utf-8") as fh:
        for (cat, pkg), es in sorted(by_pkg.items()):
            emails, types, remotes = metadata.get((cat, pkg), ([], [], []))
            # "Newest" here is by the order portage would sort, which this does not implement;
            # the ebuild rows carry every version, and this is the one with most keywords
            # falling back to the last by string, which is a label rather than a resolution.
            newest = max(es, key=lambda e: (len(e["stable_arches"]), e["version"]))
            fh.write(json.dumps({
                "category": cat,
                "package": pkg,
                "ebuilds": len(es),
                "versions": sorted({e["version"] for e in es}),
                "description": next((e["description"] for e in es if e["description"]), ""),
                "homepage": next((e["homepage"] for e in es if e["homepage"]), ""),
                "licenses": sorted({l for e in es for l in e["licenses"]}),
                "eapis": sorted({e["eapi"] for e in es if e["eapi"]}),
                "inherit": sorted({i for e in es for i in e["inherit"]}),
                "stable_arches": sorted(set(newest["stable_arches"])),
                "maintainers": emails,
                "maintainer_types": types,
                "upstream_remote_ids": remotes,
                "lines": pkg_lines[(cat, pkg)],
            }, ensure_ascii=False) + "\n")

    print("%d files, %d ebuilds, %d packages, %d with metadata.xml"
          % (n_files, len(ebuilds), len(by_pkg), len(metadata)), file=sys.stderr)


if __name__ == "__main__":
    main()
