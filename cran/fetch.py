#!/usr/bin/env python3
"""Download a chunk of CRAN source tarballs and turn them into rows.

    fetch.py --manifest chunk.tsv --lines lines.jsonl --files files.jsonl --jobs 6

The manifest is `package<TAB>version<TAB>subpath` - the subpath being the `Path:` field that a
handful of PACKAGES entries carry, empty for the rest. Output is the two JSONEachRow streams
that lib/package-lines.py defines.

Nothing is kept. A tarball is fetched into memory, read, and dropped; 19.7 GB of CRAN goes past
without ever being 19.7 GB on disk. The largest tarball on CRAN is tens of megabytes, so the
ceiling is `jobs` of those at once.

CRAN_JOBS is 6 and should stay there. cloud.r-project.org is Posit's CDN mirror and is built for
R's own installer hitting it, which is why it is used here rather than cran.r-project.org -
that host is for the official mirrors to rsync from, not for one machine to pull the archive
through. Six parallel streams against a CDN is a rounding error; sixty against the origin would
be rude.
"""
import argparse
import concurrent.futures
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import importlib.util
_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("CRAN_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("CRAN_MIRROR", "https://cloud.r-project.org")
MAX_BYTES = int(os.environ.get("CRAN_MAX_FILE_BYTES", str(1 << 20)))


def fetch(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=180) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None                      # withdrawn between PACKAGES and now
            last = e
        except Exception as e:                   # noqa: BLE001 - network, DNS, timeout
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def one(package, version, subpath):
    """-> (line rows as text, file rows as text, n_files, n_lines) for one package."""
    path = ("/" + subpath) if subpath else ""
    url = "%s/src/contrib%s/%s_%s.tar.gz" % (MIRROR, path, package, version)
    blob = fetch(url)
    if blob is None:
        return "", "", 0, 0, "missing"
    lines_out, files_out = io.StringIO(), io.StringIO()
    n_files = n_lines = 0
    try:
        wrapper = package_lines.Wrapper(1)
        for raw_path, size, data in package_lines.members(io.BytesIO(blob), MAX_BYTES):
            p = wrapper(raw_path)
            if not p or p.endswith("/"):
                continue
            row = {"package": package, "version": version, "path": p, "size": int(size),
                   "language": package_lines.language_of(p), "lines": 0, "skipped": ""}
            if data is None:
                row["skipped"] = "too_large"
            else:
                if b"\x00" in data:
                    row["skipped"] = "binary"
                else:
                    try:
                        text = data.decode("utf-8")
                    except UnicodeDecodeError:
                        row["skipped"] = "not_utf8"
                    else:
                        text = text.replace("\r\n", "\n")
                        parts = text.split("\n")
                        if parts and parts[-1] == "":
                            parts.pop()
                        for i, line in enumerate(parts, 1):
                            lines_out.write(json.dumps(
                                {"package": package, "version": version, "path": p,
                                 "line_number": i, "line": line},
                                ensure_ascii=False, separators=(",", ":")))
                            lines_out.write("\n")
                        row["lines"] = len(parts)
                        n_lines += len(parts)
            n_files += 1
            files_out.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    except Exception as e:                       # noqa: BLE001 - a corrupt archive is one package
        return "", "", 0, 0, "unreadable: %s" % e
    return lines_out.getvalue(), files_out.getvalue(), n_files, n_lines, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--lines", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("CRAN_JOBS", "6")))
    a = ap.parse_args()

    work = []
    with open(a.manifest, encoding="utf-8") as fh:
        for row in fh:
            f = row.rstrip("\n").split("\t")
            if f and f[0]:
                work.append((f[0], f[1] if len(f) > 1 else "", f[2] if len(f) > 2 else ""))

    done = files = lines = missing = bad = 0
    # errors="replace" is insurance, not the fix: safe_path() already repairs the member
    # names that are not valid UTF-8. But a chunk dying on one unencodable character after
    # downloading a gigabyte is a bad trade, and a replacement character in a path is a far
    # better outcome than losing the chunk.
    with open(a.lines, "w", encoding="utf-8", errors="replace") as lo, \
            open(a.files, "w", encoding="utf-8", errors="replace") as fo:
        with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as pool:
            for lt, ft, nf, nl, err in pool.map(lambda w: one(*w), work):
                done += 1
                if err == "missing":
                    missing += 1
                elif err:
                    bad += 1
                    print("  %s" % err, file=sys.stderr)
                lo.write(lt)
                fo.write(ft)
                files += nf
                lines += nl
    print("%d packages, %d files, %d lines, %d withdrawn, %d unreadable"
          % (done, files, lines, missing, bad), file=sys.stderr)


if __name__ == "__main__":
    main()
