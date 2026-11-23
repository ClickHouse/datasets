#!/usr/bin/env python3
"""Turn Arch Linux's package databases and packaging repositories into rows.

    build.py --out <dir> [--jobs 4]

Writes packages.jsonl, aur.jsonl, files.jsonl, lines.jsonl.

Four sources:

  geo.mirror.pkgbuild.com/{core,extra}/os/x86_64/<repo>.db   the binary package metadata
  gitlab.archlinux.org/.../packaging/state                   every pkgbase, one 758 KB tarball
  gitlab.archlinux.org/.../packaging/packages/<base>         the packaging repo, ~7 KB each
  aur.archlinux.org/packages-meta-ext-v1.json.gz             126,002 AUR packages, 15 MB

A `.db` is a tar of `<pkg>-<ver>/desc` files in pacman's own `%FIELD%` block format: a line
`%NAME%`, then the values, then a blank line. Repeated-value fields (DEPENDS, LICENSE) carry
one value per line.

PKGBUILD TEXT IS OFF BY DEFAULT, and that is a measured decision rather than an omission.

Arch publishes no bulk source for its recipes. The only route is one request per package:
126,002 of them for the AUR, which is not a reasonable thing to ask of a volunteer-run
service, and 12,580 for the official repositories against the Arch team's self-hosted GitLab.
The second looked proportionate and is not - four concurrent workers were answered with
**HTTP 429 within about three minutes**, and the limit was still in force twenty seconds
after the run stopped. So `gitlab.archlinux.org` gets left alone.

Set `ARCH_PKGBUILDS=1` to collect them anyway. It then runs SERIALLY with `ARCH_DELAY`
seconds between requests (default 1.0), which is roughly three and a half hours for one pass.
The `state` repo gives a commit hash per pkgbase, so an incremental version that re-fetches
only what changed is the right eventual shape; this is not that yet.

What is always collected needs four requests in total and burdens nobody: the three package
databases from the mirror CDN, and the AUR's own bulk metadata export.
"""
import argparse
import gzip
import io
import json
import os
import sys
import tarfile
import time
import urllib.error
import urllib.request
import importlib.util

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("ARCH_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("ARCH_MIRROR", "https://geo.mirror.pkgbuild.com")
GITLAB = os.environ.get("ARCH_GITLAB", "https://gitlab.archlinux.org/archlinux/packaging")
AUR_META = os.environ.get("ARCH_AUR_META",
                          "https://aur.archlinux.org/packages-meta-ext-v1.json.gz")
MAX_BYTES = int(os.environ.get("ARCH_MAX_FILE_BYTES", str(1 << 20)))
REPOS = os.environ.get("ARCH_REPOS", "core extra multilib").split()
# Off by default: see the module docstring. gitlab.archlinux.org returns 429 quickly.
PKGBUILDS = os.environ.get("ARCH_PKGBUILDS", "0") == "1"
DELAY = float(os.environ.get("ARCH_DELAY", "1.0"))

# Fields that may appear more than once in a desc block.
MULTI = {"LICENSE", "GROUPS", "DEPENDS", "OPTDEPENDS", "MAKEDEPENDS", "CHECKDEPENDS",
         "CONFLICTS", "PROVIDES", "REPLACES"}


def get(url, attempts=4, timeout=300):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code in (403, 404, 410):
                return None
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def parse_desc(text):
    """pacman's %FIELD% block format -> {field: [values]}."""
    out, key = {}, None
    for line in text.splitlines():
        if line.startswith("%") and line.endswith("%") and len(line) > 2:
            key = line[1:-1]
            out[key] = []
        elif line.strip() == "":
            key = None
        elif key is not None:
            out[key].append(line)
    return out


def one(field, d, default=""):
    v = d.get(field) or []
    return v[0] if v else default


def read_db(repo):
    """Every package in one repository database."""
    blob = get("%s/%s/os/x86_64/%s.db" % (MIRROR, repo, repo))
    if blob is None:
        raise RuntimeError("could not fetch the %s database" % repo)
    rows = []
    with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as t:
        for m in t:
            if not m.isfile() or not m.name.endswith("/desc"):
                continue
            d = parse_desc(t.extractfile(m).read().decode("utf-8", "replace"))
            rows.append({
                "name": one("NAME", d),
                "base": one("BASE", d) or one("NAME", d),
                "version": one("VERSION", d),
                "repo": repo,
                "arch": one("ARCH", d),
                "description": one("DESC", d),
                "url": one("URL", d),
                "licenses": d.get("LICENSE") or [],
                "groups": d.get("GROUPS") or [],
                "depends": d.get("DEPENDS") or [],
                "optdepends": d.get("OPTDEPENDS") or [],
                "makedepends": d.get("MAKEDEPENDS") or [],
                "checkdepends": d.get("CHECKDEPENDS") or [],
                "provides": d.get("PROVIDES") or [],
                "conflicts": d.get("CONFLICTS") or [],
                "replaces": d.get("REPLACES") or [],
                "compressed_size": int(one("CSIZE", d, "0") or 0),
                "installed_size": int(one("ISIZE", d, "0") or 0),
                "build_date": int(one("BUILDDATE", d, "0") or 0),
                "packager": one("PACKAGER", d),
            })
    print("  %s: %d packages" % (repo, len(rows)), file=sys.stderr)
    return rows


def read_state():
    """Every pkgbase the official repositories build, from the state repo."""
    blob = get("%s/state/-/archive/main/state-main.tar.gz" % GITLAB)
    if blob is None:
        raise RuntimeError("could not fetch the state repo")
    bases = {}
    with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as t:
        for m in t:
            if not m.isfile():
                continue
            parts = m.name.split("/")
            if len(parts) == 3:
                # `<pkgbase> <pkgver> <pkgver> <commit>`
                fields = t.extractfile(m).read().decode("utf-8", "replace").split()
                bases[parts[2]] = {"repo_dir": parts[1],
                                   "version": fields[1] if len(fields) > 1 else ""}
    print("  state: %d pkgbases" % len(bases), file=sys.stderr)
    return bases


def fetch_pkgbuild(base):
    """One packaging repository as a tarball: PKGBUILD, .SRCINFO, patches, install scripts."""
    blob = get("%s/packages/%s/-/archive/main/%s-main.tar.gz" % (GITLAB, base, base),
               attempts=3, timeout=120)
    if blob is None:
        return base, None, "not available"
    out = []
    try:
        wrapper = package_lines.Wrapper(1)
        for raw, size, data in package_lines.members(
                io.BytesIO(blob), MAX_BYTES, allow_zip=False, compression="gz"):
            path = wrapper(raw)
            if not path or path.endswith("/"):
                continue
            row = {"base": base, "path": path, "size": int(size),
                   "language": package_lines.language_of(path), "lines": 0, "skipped": "",
                   "_text": None}
            if data is None:
                row["skipped"] = "too_large"
            elif b"\x00" in data:
                row["skipped"] = "binary"
            else:
                try:
                    row["_text"] = data.decode("utf-8")
                except UnicodeDecodeError:
                    row["skipped"] = "not_utf8"
            out.append(row)
    except Exception as e:                       # noqa: BLE001
        return base, None, str(e)
    return base, out, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("ARCH_JOBS", "4")))
    ap.add_argument("--limit", type=int, default=0)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)

    print("reading the package databases", file=sys.stderr)
    packages = []
    for repo in REPOS:
        packages.extend(read_db(repo))

    # The state repo lives on gitlab.archlinux.org too, and it is only needed to enumerate
    # pkgbases for the text fetch. With the text off, the default path touches their GitLab
    # ZERO times - three database files from the mirror CDN and one export from the AUR.
    todo = []
    if PKGBUILDS:
        print("reading the state repo", file=sys.stderr)
        todo = sorted(read_state())
        if a.limit:
            todo = todo[:a.limit]

    base_lines = {}
    bad = 0
    if not PKGBUILDS:
        print("skipping the packaging repositories: ARCH_PKGBUILDS is not 1, and "
              "gitlab.archlinux.org rate-limits", file=sys.stderr)
    else:
        print("fetching %d packaging repositories, serially, %.1fs apart (about %.1f hours)"
              % (len(todo), DELAY, len(todo) * DELAY / 3600), file=sys.stderr)
    with open(os.path.join(a.out, "files.jsonl"), "w", encoding="utf-8") as ff, \
         open(os.path.join(a.out, "lines.jsonl"), "w", encoding="utf-8") as lf:
        done = 0
        for base_name in todo:
            time.sleep(DELAY)
            base, rows, err = fetch_pkgbuild(base_name)
            done += 1
            if done % 500 == 0:
                print("  %d of %d" % (done, len(todo)), file=sys.stderr)
            if err:
                bad += 1
                print("  %s: %s" % (base, err), file=sys.stderr)
                continue
            total = 0
            for row in rows:
                text = row.pop("_text")
                if text is not None:
                    parts = text.replace("\r\n", "\n").split("\n")
                    if parts and parts[-1] == "":
                        parts.pop()
                    for i, line in enumerate(parts, 1):
                        lf.write(json.dumps(
                            {"base": base, "path": row["path"], "line_number": i, "line": line},
                            ensure_ascii=False, separators=(",", ":")) + "\n")
                    row["lines"] = len(parts)
                    total += len(parts)
                ff.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
            base_lines[base] = total
    if PKGBUILDS:
        print("  %d packaging repositories, %d unavailable" % (len(base_lines), bad),
              file=sys.stderr)

    with open(os.path.join(a.out, "packages.jsonl"), "w", encoding="utf-8") as fh:
        for p in packages:
            p["lines"] = base_lines.get(p["base"], 0)
            fh.write(json.dumps(p, ensure_ascii=False) + "\n")

    print("fetching the AUR metadata", file=sys.stderr)
    blob = get(AUR_META)
    if blob is None:
        raise RuntimeError("could not fetch the AUR metadata")
    aur = json.load(gzip.GzipFile(fileobj=io.BytesIO(blob)))
    with open(os.path.join(a.out, "aur.jsonl"), "w", encoding="utf-8") as fh:
        for p in aur:
            fh.write(json.dumps({
                "name": p.get("Name") or "",
                "base": p.get("PackageBase") or "",
                "version": p.get("Version") or "",
                "description": p.get("Description") or "",
                "url": p.get("URL") or "",
                "licenses": p.get("License") or [],
                "keywords": p.get("Keywords") or [],
                "depends": p.get("Depends") or [],
                "make_depends": p.get("MakeDepends") or [],
                "maintainer": p.get("Maintainer") or "",
                "submitter": p.get("Submitter") or "",
                "votes": int(p.get("NumVotes") or 0),
                "popularity": float(p.get("Popularity") or 0),
                "out_of_date": int(p.get("OutOfDate") or 0),
                "first_submitted": int(p.get("FirstSubmitted") or 0),
                "last_modified": int(p.get("LastModified") or 0),
            }, ensure_ascii=False) + "\n")
    print("%d binary packages, %d pkgbases with text, %d AUR packages"
          % (len(packages), len(base_lines), len(aur)), file=sys.stderr)


if __name__ == "__main__":
    main()
