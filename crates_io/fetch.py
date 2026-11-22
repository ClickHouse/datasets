#!/usr/bin/env python3
"""Download a chunk of .crate archives and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 6

A `.crate` is a gzipped tar that Cargo builds from the package directory, wrapped in
`<name>-<version>/`. One archive per crate, streamed straight out of the HTTP response; the
writer, the buffering and the extraction are all lib/package-lines.py.

CRATES_MIRROR is static.crates.io, the CDN every `cargo build` in the world pulls from.
crates.io's crawler policy asks for a user agent that says who you are and how to reach you,
which CRATES_UA does; do not remove it.
"""
import argparse
import concurrent.futures
import importlib.util
import json
import os
import sys
import time
import urllib.error
import urllib.request

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("CRATES_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("CRATES_MIRROR", "https://static.crates.io")
MAX_BYTES = int(os.environ.get("CRATES_MAX_FILE_BYTES", str(1 << 20)))
package_lines.FLUSH_BYTES = int(os.environ.get("CRATES_FLUSH_BYTES", str(8 << 20)))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=300)
        except urllib.error.HTTPError as e:
            if e.code in (403, 404):
                return None                      # yanked and purged, or never published
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def one(crate, sink):
    name, version = crate["name"], crate["version"]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    url = "%s/crates/%s/%s-%s.crate" % (MIRROR, name, name, version)
    resp = open_url(url)
    if resp is None:
        return 0, 0, "%s %s: not on the CDN" % (name, version)
    try:
        wrapper = package_lines.Wrapper(1)
        for raw, size, data in package_lines.members(resp, MAX_BYTES, allow_zip=False,
                                                     compression="gz"):
            p = wrapper(raw)
            if not p or p.endswith("/"):
                continue
            row = {"name": name, "version": version, "path": p, "size": int(size),
                   "language": package_lines.language_of(p), "lines": 0, "skipped": ""}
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
                        buf.add_line(json.dumps(
                            {"name": name, "version": version, "path": p,
                             "line_number": i, "line": line},
                            ensure_ascii=False, separators=(",", ":")) + "\n")
                    row["lines"] = len(parts)
                    n_lines += len(parts)
            n_files += 1
            buf.add_file(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    except Exception as e:                       # noqa: BLE001 - one bad crate, not the run
        buf.discard()
        return 0, 0, "%s %s: %s (nothing written; refetched next run)" % (name, version, e)
    finally:
        resp.close()
    buf.commit()
    return n_files, n_lines, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--lines", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("CRATES_JOBS", "6")))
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
    print("%d crates, %d files, %d lines, %d with problems" % (done, files, lines, bad),
          file=sys.stderr)


if __name__ == "__main__":
    main()
