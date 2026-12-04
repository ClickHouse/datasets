#!/usr/bin/env python3
"""Make `Sources` indexes for the releases that never had them: buzz, rex and bo.

    listing_sources.py --base https://archive.debian.org/debian --release bo --out <dir> \
        [--hints Packages.main.i386 ...]

Writes <dir>/Sources.<component> in the format parse_sources.py reads, and prints one line of
counts. Before hamm (1998) the archive kept source packages as files under
dists/<release>/<component>/source/<section>/ with no index, so the index is rebuilt from the
directory listings:

- A `.dsc` is a source package's own description - Source, Version, Files - and is turned into
  the record a Sources index would have had, with `Directory:` the directory it was found in.
  bo has one for nearly every package, rex for about half.
- Files no .dsc accounts for are the older form, an upstream-or-Debian tarball with a .diff.gz
  beside it and nothing describing them. rex names them `<name>_<version>.tar.gz`, which splits
  exactly. buzz names them `<name>-<version>.tar.gz`, which does not - `wg15-locale-1-1` - so the
  split is the first `-<digit>` after which the name is one buzz's binary index knows (--hints),
  and the first `-<digit>` at all when none is. Their sizes come from HEAD; the listing rounds.
  Such records have no Format, and Files lines carry `-` where the MD5 would be.

The output says what it made, so a release is never silently short: `dsc`, `paired`, and the
tarballs that could not be named at all.
"""
import argparse
import html
import json
import re
import sys
import time
import urllib.error
import urllib.request

UA = "ClickHouse public datasets (datasets@clickhouse.com)"
HREF = re.compile(r'href="([^"?#]+)"')


def get(url, method="GET", attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA}, method=method)
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read() if method == "GET" else int(r.headers.get("Content-Length", "0"))
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            last = e
        except Exception as e:                       # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def listing(url):
    """-> (subdirectories, files) of an Apache index page, names only."""
    body = get(url)
    if body is None:
        return [], []
    dirs, files = [], []
    for h in HREF.findall(body.decode("latin-1")):
        h = html.unescape(h)
        if h.startswith(("/", "http:", "https:", "..")):
            continue
        (dirs if h.endswith("/") else files).append(h.rstrip("/"))
    return dirs, files


def dsc_fields(text):
    """The control paragraph of a .dsc, PGP armour removed. Field names as written."""
    lines, inside = [], False
    for line in text.split("\n"):
        if line.startswith("-----BEGIN PGP SIGNED MESSAGE"):
            inside = True
            continue
        if line.startswith("-----BEGIN PGP SIGNATURE"):
            break
        if inside and line.startswith("Hash:") and not lines:
            continue
        lines.append(line)
    rec, key = {}, None
    for line in lines:
        if not line.strip():
            if rec:
                break
            continue
        if line[0] in " \t":
            if key:
                rec[key] += "\n" + line.strip()
            continue
        k, _, v = line.partition(":")
        key = k.strip()
        rec[key] = v.strip()
    return rec


def split_hyphen(stem, hints):
    cuts = [m.start() for m in re.finditer(r"-(?=\d)", stem)]
    for c in cuts:
        if stem[:c] in hints:
            return stem[:c], stem[c + 1:]
    if cuts:
        return stem[:cuts[0]], stem[cuts[0] + 1:]
    return None


def hint_names(paths):
    out = set()
    for p in paths:
        text = open(p, "rb").read().decode("latin-1")
        for m in re.finditer(r"^(?:package|source): *([^\s(]+)", text, re.M | re.I):
            out.add(m.group(1))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--release", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--hints", action="append", default=[])
    a = ap.parse_args()
    hints = hint_names(a.hints)
    counts = {"dsc": 0, "paired": 0, "unnamed": 0}
    for comp in ("main", "contrib", "non-free"):
        top = "dists/%s/%s/source" % (a.release, comp)
        dirs, files = listing("%s/%s/" % (a.base, top))
        where = [(top, files)]
        for d in dirs:
            sub = "%s/%s" % (top, d)
            where.append((sub, listing("%s/%s/" % (a.base, sub))[1]))
        records = []
        for directory, names in where:
            names = set(names)
            used = set()
            for n in sorted(x for x in names if x.endswith(".dsc")):
                body = get("%s/%s/%s" % (a.base, directory, n))
                if body is None:
                    continue
                rec = dsc_fields(body.decode("latin-1"))
                if not rec.get("Source") or not rec.get("Version") or not rec.get("Files"):
                    continue
                for line in rec["Files"].split("\n"):
                    f = line.split()
                    if len(f) >= 3:
                        used.add(f[2])
                used.add(n)
                rec["Package"] = rec.pop("Source")
                rec["Directory"] = directory
                records.append(rec)
                counts["dsc"] += 1
            for n in sorted(x for x in names - used if x.endswith(".tar.gz")):
                stem = n[:-len(".tar.gz")]
                if "_" in stem:
                    name, _, version = stem.partition("_")
                else:
                    nv = split_hyphen(stem, hints)
                    if not nv:
                        counts["unnamed"] += 1
                        print("  cannot name %s/%s" % (directory, n), file=sys.stderr)
                        continue
                    name, version = nv
                files = [n] + ([stem + ".diff.gz"] if stem + ".diff.gz" in names else [])
                lines = []
                for fn in files:
                    size = get("%s/%s/%s" % (a.base, directory, fn), method="HEAD") or 0
                    lines.append("- %d %s" % (size, fn))
                records.append({"Package": name, "Version": version, "Directory": directory,
                                "Files": "\n".join(lines)})
                counts["paired"] += 1
        if not records:
            continue
        with open("%s/Sources.%s" % (a.out, comp), "w", encoding="utf-8") as out:
            for rec in records:
                for k, v in rec.items():
                    v = v.replace("\n", "\n ")
                    out.write("%s:%s%s\n" % (k, "\n " if k == "Files" else " ", v if k != "Files" else v.lstrip()))
                out.write("\n")
        print(comp)
    print(json.dumps(counts), file=sys.stderr)


if __name__ == "__main__":
    main()
