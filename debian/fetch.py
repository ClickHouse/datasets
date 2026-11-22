#!/usr/bin/env python3
"""Download a chunk of Debian source packages and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 6

The manifest is what parse_sources.py emits: one JSON object per source package, listing the
tarballs it is made of and how each grafts into one source tree.

NOTHING IS BUFFERED. The archive is read straight out of the HTTP response - `tarfile` in
stream mode, one pass, forward only - because the biggest source package in Debian is
texlive-extra at 3.3 GB and there are 54 over 300 MB. Six workers holding one of those each
would be 20 GB of memory to skip files they were always going to skip. One member at a time, and
members over the size cap are never read at all.

DEB_JOBS is 6 against deb.debian.org, which is a CDN in front of the mirror network and serves
the world's apt. Six streams is a rounding error there; the same six against a volunteer mirror
would not be, so do not change DEB_MIRROR to one.
"""
import argparse
import concurrent.futures
import gzip
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request
import importlib.util

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("DEB_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("DEB_MIRROR", "https://deb.debian.org/debian")
MAX_BYTES = int(os.environ.get("DEB_MAX_FILE_BYTES", str(1 << 20)))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=600)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            last = e
        except Exception as e:                       # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def emit(rows_lines, rows_files, package, version, archive, path, size, data):
    row = {"package": package, "version": version, "archive": archive, "path": path,
           "size": int(size), "language": package_lines.language_of(path),
           "lines": 0, "skipped": ""}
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
            text = text.replace("\r\n", "\n")
            parts = text.split("\n")
            if parts and parts[-1] == "":
                parts.pop()
            for i, line in enumerate(parts, 1):
                rows_lines.write(json.dumps(
                    {"package": package, "version": version, "archive": archive,
                     "path": path, "line_number": i, "line": line},
                    ensure_ascii=False, separators=(",", ":")))
                rows_lines.write("\n")
            row["lines"] = len(parts)
    rows_files.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    return row["lines"]


def one(pkg):
    name, version, directory = pkg["package"], pkg["version"], pkg["directory"]
    lines_out, files_out = io.StringIO(), io.StringIO()
    n_files = n_lines = 0
    missing = []
    for a in pkg["archives"]:
        url = "%s/%s/%s" % (MIRROR, directory, a["name"])
        resp = open_url(url)
        if resp is None:
            missing.append(a["name"])
            continue
        try:
            if a["archive"] == "diff":
                # A format 1.0 .diff.gz is one patch against the upstream tree, not an archive.
                data = gzip.GzipFile(fileobj=resp).read()
                if len(data) > MAX_BYTES:
                    data = None
                n_lines += emit(lines_out, files_out, name, version, "diff",
                                a["name"], a["size"], data)
                n_files += 1
                continue
            for raw, size, data in package_lines.members(resp, MAX_BYTES, allow_zip=False):
                p = package_lines.strip(raw, a["strip"])
                if not p or p.endswith("/"):
                    continue
                n_lines += emit(lines_out, files_out, name, version, a["archive"],
                                a["prefix"] + p, size, data)
                n_files += 1
        except Exception as e:                       # noqa: BLE001 - one bad archive, not the run
            return "", "", 0, 0, "%s/%s: %s" % (name, a["name"], e)
        finally:
            resp.close()
    err = ("missing: " + ", ".join(missing)) if missing else ""
    return lines_out.getvalue(), files_out.getvalue(), n_files, n_lines, err


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--lines", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("DEB_JOBS", "6")))
    a = ap.parse_args()

    work = [json.loads(l) for l in open(a.manifest, encoding="utf-8") if l.strip()]
    done = files = lines = bad = 0
    # errors="replace" is insurance, not the fix: safe_path() already repairs the member
    # names that are not valid UTF-8. But a chunk dying on one unencodable character after
    # downloading a gigabyte is a bad trade, and a replacement character in a path is a far
    # better outcome than losing the chunk.
    with open(a.lines, "w", encoding="utf-8", errors="replace") as lo, \
            open(a.files, "w", encoding="utf-8", errors="replace") as fo:
        with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as pool:
            for lt, ft, nf, nl, err in pool.map(one, work):
                done += 1
                if err:
                    bad += 1
                    print("  %s" % err, file=sys.stderr)
                lo.write(lt)
                fo.write(ft)
                files += nf
                lines += nl
    print("%d source packages, %d files, %d lines, %d with problems"
          % (done, files, lines, bad), file=sys.stderr)


if __name__ == "__main__":
    main()
