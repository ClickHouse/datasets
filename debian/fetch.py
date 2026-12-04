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
# The release tables have `release` in front of the key; its value goes into every row. Empty for
# the sid tables, which have no such column.
RELEASE = os.environ.get("DEB_ROW_RELEASE", "")
MAX_BYTES = int(os.environ.get("DEB_MAX_FILE_BYTES", str(1 << 20)))
package_lines.FLUSH_BYTES = int(os.environ.get("DEB_FLUSH_BYTES", str(8 << 20)))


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


def emit(buf, package, version, archive, path, size, data):
    row = {"release": RELEASE} if RELEASE else {}
    row.update({"package": package, "version": version, "archive": archive, "path": path,
           "size": int(size), "language": package_lines.language_of(path),
           "lines": 0, "skipped": ""})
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
            lead = {"release": RELEASE} if RELEASE else {}
            for i, line in enumerate(parts, 1):
                buf.add_line(json.dumps(
                    dict(lead, package=package, version=version, archive=archive,
                         path=path, line_number=i, line=line),
                    ensure_ascii=False, separators=(",", ":")) + "\n")
            row["lines"] = len(parts)
    buf.add_file(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    return row["lines"]


def one(pkg, sink):
    name, version, directory = pkg["package"], pkg["version"], pkg["directory"]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    missing = []
    try:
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
                    n_lines += emit(buf, name, version, "diff", a["name"], a["size"], data)
                    n_files += 1
                    continue
                wrapper = package_lines.Wrapper(a["strip"])
                for raw, size, data in package_lines.members(
                        resp, MAX_BYTES, allow_zip=False,
                        compression=package_lines.compression_of(a["name"])):
                    p = wrapper(raw)
                    if not p or p.endswith("/"):
                        continue
                    n_lines += emit(buf, name, version, a["archive"],
                                    a["prefix"] + p, size, data)
                    n_files += 1
            finally:
                resp.close()
    except Exception as e:                       # noqa: BLE001 - one bad package, not the run
        buf.discard()
        return 0, 0, "%s: %s (nothing of it written; the next run refetches it)" % (name, e)
    buf.commit()
    return n_files, n_lines, ("missing: " + ", ".join(missing)) if missing else ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--lines", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("DEB_JOBS", "6")))
    a = ap.parse_args()

    work = [json.loads(l) for l in open(a.manifest, encoding="utf-8") if l.strip()]
    sink = package_lines.Sink(a.lines, a.files)
    done = files = lines = bad = 0
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as pool:
            futures = [pool.submit(one, w, sink) for w in work]
            for fut in concurrent.futures.as_completed(futures):
                nf, nl, err = fut.result()
                done += 1
                if err:
                    bad += 1
                    print("  %s" % err, file=sys.stderr)
                files += nf
                lines += nl
    finally:
        sink.close()
    print("%d source packages, %d files, %d lines, %d with problems"
          % (done, files, lines, bad), file=sys.stderr)


if __name__ == "__main__":
    main()
