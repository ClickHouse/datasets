#!/usr/bin/env python3
"""Download a chunk of npm packages and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 12

NO PER-PACKAGE METADATA REQUEST IS NEEDED. An npm tarball lives at a URL made entirely out of
the name and the version, including for scoped packages, where the scope is dropped from the
filename but kept in the path:

    express@4.21.2        -> /express/-/express-4.21.2.tgz
    @types/node@20.0.0    -> /@types/node/-/node-20.0.0.tgz

Verified against the registry. That halves the request count for this dataset - the index
comes from deps.dev in BigQuery, so the registry is only ever asked for tarballs.

Every npm tarball wraps its contents in a directory called `package/`, whatever the package
is named, and `Wrapper` strips it.
"""
import argparse
import concurrent.futures
import importlib.util
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("NPM_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
REGISTRY = os.environ.get("NPM_REGISTRY", "https://registry.npmjs.org")
MAX_BYTES = int(os.environ.get("NPM_MAX_FILE_BYTES", str(1 << 20)))
package_lines.FLUSH_BYTES = int(os.environ.get("NPM_FLUSH_BYTES", str(8 << 20)))


def tarball_url(name, version):
    # The scope stays in the path and is dropped from the filename.
    stem = name.rsplit("/", 1)[-1]
    return "%s/%s/-/%s-%s.tgz" % (REGISTRY, urllib.parse.quote(name, safe="/@"),
                                  urllib.parse.quote(stem, safe="@"),
                                  urllib.parse.quote(version, safe=""))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=300)
        except urllib.error.HTTPError as e:
            if e.code in (403, 404, 410):
                return None
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def one(pkg, sink):
    name, version = pkg["name"], pkg["version"]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    resp = None
    try:
        resp = open_url(tarball_url(name, version))
        if resp is None:
            return 0, 0, "%s %s: not downloadable" % (name, version)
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
    except Exception as e:                       # noqa: BLE001 - one bad package, not the run
        buf.discard()
        return 0, 0, "%s %s: %s (nothing written; refetched next run)" % (name, version, e)
    finally:
        if resp is not None:
            resp.close()
    buf.commit()
    return n_files, n_lines, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--lines", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("NPM_JOBS", "12")))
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
                    if bad <= 50:
                        print("  %s" % err, file=sys.stderr)
                files += nf
                lines += nl
    finally:
        sink.close()
    print("%d packages, %d files, %d lines, %d with problems" % (done, files, lines, bad),
          file=sys.stderr)


if __name__ == "__main__":
    main()
