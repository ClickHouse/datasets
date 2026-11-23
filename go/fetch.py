#!/usr/bin/env python3
"""Download a chunk of Go modules and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 8

TWO THINGS ABOUT GO ARE UNLIKE EVERY OTHER REGISTRY HERE.

1. THE PATH IS CASE-ESCAPED. A module path or version containing an uppercase letter is
   written with `!` before its lowercase form, because the proxy has to be servable from a
   case-insensitive filesystem. `github.com/Azure/azure-sdk-for-go` is
   `github.com/!azure/azure-sdk-for-go`, and the unescaped form is a plain 404 rather than a
   redirect - verified.

2. THE ZIP PREFIX IS THE WHOLE MODULE PATH, not one directory. Entries are
   `github.com/stretchr/testify@v1.9.0/assert/assertions.go`, so the shared `Wrapper`, which
   strips ONE leading component, would leave `stretchr/testify@v1.9.0/...` behind. The prefix
   is known exactly - `<module>@<version>/` - so it is stripped by name instead.

Go module zips are zips, so they are buffered: `zipfile` seeks to the central directory at
the end of the file. GO_MAX_ZIP_BYTES caps what will be held for one.
"""
import argparse
import concurrent.futures
import importlib.util
import io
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

UA = os.environ.get("GO_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
PROXY = os.environ.get("GO_PROXY", "https://proxy.golang.org")
MAX_BYTES = int(os.environ.get("GO_MAX_FILE_BYTES", str(1 << 20)))
MAX_ZIP = int(os.environ.get("GO_MAX_ZIP_BYTES", str(1 << 30)))
package_lines.FLUSH_BYTES = int(os.environ.get("GO_FLUSH_BYTES", str(8 << 20)))


def escape(s):
    """Go's module path case-encoding: an uppercase letter becomes `!` + its lowercase."""
    return "".join("!" + c.lower() if c.isupper() else c for c in s)


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=600)
        except urllib.error.HTTPError as e:
            # 410 Gone is a module withdrawn from the proxy; 404 is one it never cached.
            if e.code in (403, 404, 410):
                return None
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def one(mod, sink):
    name, version = mod["name"], mod["version"]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    url = "%s/%s/@v/%s.zip" % (PROXY, escape(name), escape(version))
    prefix = "%s@%s/" % (name, version)
    resp = None
    try:
        resp = open_url(url)
        if resp is None:
            return 0, 0, "%s %s: not downloadable" % (name, version)
        blob = resp.read(MAX_ZIP + 1)
        if len(blob) > MAX_ZIP:
            return 0, 0, "%s %s: zip over %d bytes" % (name, version, MAX_ZIP)
        for raw, size, data in package_lines.members(io.BytesIO(blob), MAX_BYTES,
                                                     allow_zip=True):
            p = package_lines.safe_path(raw)
            # The prefix is the whole module path, not one component.
            if p.startswith(prefix):
                p = p[len(prefix):]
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
    except Exception as e:                       # noqa: BLE001 - one bad module, not the run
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
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("GO_JOBS", "8")))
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
    print("%d modules, %d files, %d lines, %d with problems" % (done, files, lines, bad),
          file=sys.stderr)


if __name__ == "__main__":
    main()
