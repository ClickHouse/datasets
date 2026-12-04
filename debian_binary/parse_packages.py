#!/usr/bin/env python3
"""Read Debian's binary `Packages` indexes into package rows and a download manifest.

    parse_packages.py --rows packages.jsonl --manifest manifest.jsonl \
        --translation Translation-en.main ... main:Packages.main.amd64 main:Packages.main.all ...

Each positional argument is `<component>:<path to an uncompressed Packages file>`. The format is
Debian Control Format, the same as `Sources`: `Field: value`, continuation lines indented,
records separated by a blank line.

ONE .deb IS LISTED TWICE, and the manifest must not fetch it twice. `binary-amd64/Packages`
carries the `Architecture: all` packages as well as the amd64 ones, for the apt clients that
predate `binary-all/`; `binary-all/Packages` carries them again. 38,081 of 38,883 arch:all
packages were in both on 2026-12-01 - and the 802 that were not are the reason both are read.
The pool path (`Filename:`) identifies a .deb exactly, so that is the dedup key.

The KEY IS (package, version, architecture), never the name: 926 (package, architecture) pairs
were in sid at two versions at once on the same day, for the same reason a source package can
be - a transition half done.

`Description:` in a Packages file is only the one-line synopsis; the long text lives in
`i18n/Translation-en`, keyed by `Description-md5`. It is joined in here because it is free and
because the long description is how a human finds a package.
"""
import argparse
import json

from collections import OrderedDict


def records(text):
    rec, key = OrderedDict(), None
    for line in text.split("\n"):
        if not line.strip():
            if rec:
                yield rec
                rec, key = OrderedDict(), None
            continue
        if line[0] in " \t":
            if key:
                rec[key] = rec[key] + "\n" + line[1:]
            continue
        k, _, v = line.partition(":")
        key = k.strip()
        # FIELD NAMES ARE CASE-INSENSITIVE, and the indexes of the 1990s use that: buzz (1996)
        # writes `filename:`, `size:` and `md5sum:`, and as late as slink (1999) `installed-size`
        # and `source` are lowercase in every record. One spelling per field, the modern one.
        key = CANONICAL.get(key.lower(), key)
        rec[key] = v.strip()
    if rec:
        yield rec


def decode(raw):
    """UTF-8 line by line, Latin-1 for a line that is not.

    The old indexes predate UTF-8 in Debian: a maintainer's name in potato is as likely Latin-1.
    Per line, so one such name does not turn the rest of a file into mojibake.
    """
    out = []
    for line in raw.split(b"\n"):
        try:
            out.append(line.decode("utf-8"))
        except UnicodeDecodeError:
            out.append(line.decode("latin-1"))
    return "\n".join(out)


def number(value):
    try:
        return int(value.strip() or 0)
    except ValueError:
        return 0


def comma_list(value):
    """Split a relationship field on top-level commas, keeping alternatives and qualifiers.

    `libc6 (>= 2.38), default-mta | mail-transport-agent` is two elements, the second of which
    is a choice and stays one string.
    """
    out, depth, cur = [], 0, []
    for ch in value.replace("\n", " "):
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
    return [" ".join(x.split()) for x in out if x.strip()]


def long_text(value):
    """Debian's description continuation lines: a lone `.` is a blank line."""
    return "\n".join("" if l.strip() == "." else l[1:] if l.startswith(" ") else l
                     for l in value.split("\n"))


# Fields given a column of their own; everything else goes into `extra`, verbatim.
KNOWN = {
    "Package", "Version", "Architecture", "Source", "Section", "Priority", "Essential",
    "Multi-Arch", "Maintainer", "Homepage", "Installed-Size", "Size", "SHA256", "MD5sum",
    "Filename", "Depends", "Pre-Depends", "Recommends", "Suggests", "Enhances", "Breaks",
    "Conflicts", "Replaces", "Provides", "Built-Using", "Static-Built-Using", "Tag",
    "Description", "Description-md5", "Protected",
}
CANONICAL = {k.lower(): k for k in KNOWN | {"Description-en"}}


def translations(paths):
    out = {}
    for p in paths:
        with open(p, "rb") as f:
            for rec in records(decode(f.read())):
                md5, d = rec.get("Description-md5"), rec.get("Description-en")
                if md5 and d is not None:
                    out[md5] = d
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("packages", nargs="+", help="<component>:<path>")
    ap.add_argument("--rows", required=True)
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--translation", action="append", default=[])
    ap.add_argument("--rewrite", action="append", default=[],
                    help="OLD=NEW: a Filename starting with OLD starts with NEW instead")
    a = ap.parse_args()
    # The first two releases name their .debs by where they were on the 1996 FTP site,
    # `Debian-1.1/binary-i386/...`; the archive has them under dists/ now. The path stored is the
    # one that can be fetched.
    rewrites = [r.split("=", 1) for r in a.rewrite]

    desc = translations(a.translation)
    seen, entries = set(), []
    for spec in a.packages:
        component, _, path = spec.partition(":")
        with open(path, "rb") as f:
            for rec in records(decode(f.read())):
                fn = rec.get("Filename", "")
                for old, new in rewrites:
                    if fn.startswith(old):
                        fn = rec["Filename"] = new + fn[len(old):]
                        break
                # Until 1997 dpkg kept the Debian revision in a field of its own - `Version: 1.9`,
                # `Revision: 11` is byacc_1.9-11.deb - and 68 packages of rex and bo are written
                # that way. Joined the way dpkg joined them, so that a version means the same in
                # every release; the field itself stays in `extra`.
                rev = rec.get("revision", rec.get("Revision", ""))
                if rev and rec.get("Version") and not rec["Version"].endswith("-" + rev):
                    rec["Version"] = rec["Version"] + "-" + rev
                if not (rec.get("Package") and rec.get("Version") and fn) or fn in seen:
                    continue
                seen.add(fn)
                entries.append((component, rec))

    # Sorted by pool path, so chunk boundaries are a pure function of the index: a resumed run
    # cuts the same chunks as the run it is resuming, and a chunk's marker means the same thing.
    entries.sort(key=lambda e: e[1]["Filename"])
    no_desc = 0
    with open(a.rows, "w", encoding="utf-8") as rows, open(a.manifest, "w", encoding="utf-8") as man:
        for component, rec in entries:
            src = rec.get("Source", "")
            # `Source: foo (1.2-3)` when the binary's version differs from its source's (binNMUs,
            # and every package whose source uses a different version scheme); plain `foo`
            # otherwise; absent when the source has the binary's own name and version.
            if "(" in src:
                src_name, _, rest = src.partition("(")
                src_name, src_version = src_name.strip(), rest.rstrip(")").strip()
            else:
                src_name, src_version = (src or rec["Package"]), rec["Version"]
            synopsis, _, body = rec.get("Description", "").partition("\n")
            md5 = rec.get("Description-md5", "")
            full = desc.get(md5)
            if full is not None:
                synopsis, _, body = full.partition("\n")
            elif not body:
                no_desc += 1
            man.write(json.dumps({
                "package": rec["Package"], "version": rec["Version"],
                "architecture": rec.get("Architecture", ""), "filename": rec["Filename"],
                "size": number(rec.get("Size", "")), "sha256": rec.get("SHA256", ""),
                # Before sarge (2005) the index has no SHA256, only MD5sum; fetch.py checks
                # whichever there is.
                "md5": rec.get("MD5sum", ""),
            }, separators=(",", ":")) + "\n")
            rows.write(json.dumps({
                "package": rec["Package"], "version": rec["Version"],
                "architecture": rec.get("Architecture", ""), "component": component,
                "source": src_name, "source_version": src_version,
                "section": rec.get("Section", ""), "priority": rec.get("Priority", ""),
                "essential": rec.get("Essential", "").lower() == "yes",
                "protected": rec.get("Protected", "").lower() == "yes",
                "multi_arch": rec.get("Multi-Arch", ""),
                "maintainer": rec.get("Maintainer", ""), "homepage": rec.get("Homepage", ""),
                "installed_size": number(rec.get("Installed-Size", "")),
                "deb_size": number(rec.get("Size", "")),
                "deb_sha256": rec.get("SHA256", ""), "filename": rec["Filename"],
                "depends": comma_list(rec.get("Depends", "")),
                "pre_depends": comma_list(rec.get("Pre-Depends", "")),
                "recommends": comma_list(rec.get("Recommends", "")),
                "suggests": comma_list(rec.get("Suggests", "")),
                "enhances": comma_list(rec.get("Enhances", "")),
                "breaks": comma_list(rec.get("Breaks", "")),
                "conflicts": comma_list(rec.get("Conflicts", "")),
                "replaces": comma_list(rec.get("Replaces", "")),
                "provides": comma_list(rec.get("Provides", "")),
                "built_using": comma_list(rec.get("Built-Using", "")),
                "static_built_using": comma_list(rec.get("Static-Built-Using", "")),
                "tags": comma_list(rec.get("Tag", "")),
                "synopsis": synopsis.strip(), "description": long_text(body),
                "extra": {k: v for k, v in rec.items() if k not in KNOWN},
            }, ensure_ascii=False, separators=(",", ":")) + "\n")
    print("%d binary packages (%d without a long description)" % (len(entries), no_desc))


if __name__ == "__main__":
    main()
