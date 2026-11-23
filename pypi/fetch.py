#!/usr/bin/env python3
"""Download a chunk of PyPI source distributions and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 6

An sdist is a .tar.gz, a .zip, or occasionally a .tar.bz2, named in the manifest, so the
compression comes from the filename rather than from sniffing. Zips have to be buffered -
`zipfile` needs to seek to the central directory at the end - which is why `allow_zip` exists
in the shared reader and why PYPI_MAX_SDIST_BYTES caps what will be held in memory for one.

Downloads come from files.pythonhosted.org, the CDN PyPI puts in front of its storage for
exactly this. Six at a time. PyPI is run by a nonprofit and serves the whole Python world;
PYPI_JOBS is not a dial to turn up because a load is taking a while.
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
import urllib.parse
import urllib.request

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("PYPI_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
FILES = os.environ.get("PYPI_FILES", "https://files.pythonhosted.org/packages")
MAX_BYTES = int(os.environ.get("PYPI_MAX_FILE_BYTES", str(1 << 20)))
MAX_SDIST = int(os.environ.get("PYPI_MAX_SDIST_BYTES", str(2 << 30)))
package_lines.FLUSH_BYTES = int(os.environ.get("PYPI_FLUSH_BYTES", str(8 << 20)))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=600)
        except urllib.error.HTTPError as e:
            # 404 and 410 are a file PyPI no longer serves - a release deleted by its owner
            # after the metadata snapshot was taken. Routine, and the index cross-check is
            # what notices if it stops being routine.
            if e.code in (403, 404, 410):
                return None
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def compression_for(filename):
    low = filename.lower()
    if low.endswith(".zip"):
        return None                              # handled by the zip path
    for suffix, name in ((".tar.gz", "gz"), (".tgz", "gz"), (".tar.bz2", "bz2"),
                         (".tbz2", "bz2"), (".tar.xz", "xz"), (".tar.lzma", "lzma"),
                         (".tar", "")):
        if low.endswith(suffix):
            return name
    return "gz"


def one(proj, sink):
    name, version, path = proj["name"], proj["version"], proj["path"]
    filename = path.rsplit("/", 1)[-1]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    # Quote the path: PyPI accepted filenames with spaces in them for years - `appwsgi 808`
    # has four - and urllib refuses an unquoted URL outright rather than escaping it.
    url = "%s/%s" % (FILES, urllib.parse.quote(path, safe="/"))
    resp = None
    try:
        resp = open_url(url)
        if resp is None:
            return 0, 0, "GONE %s %s: the file host no longer serves it" % (name, version)
        is_zip = filename.lower().endswith(".zip")
        source = resp
        if is_zip:
            # zipfile seeks; the stream has to land in memory first.
            blob = resp.read(MAX_SDIST + 1)
            if len(blob) > MAX_SDIST:
                return 0, 0, "%s %s: zip over %d bytes" % (name, version, MAX_SDIST)
            source = io.BytesIO(blob)
        wrapper = package_lines.Wrapper(1)
        for raw, size, data in package_lines.members(
                source, MAX_BYTES, allow_zip=is_zip,
                compression=None if is_zip else compression_for(filename)):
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
    except Exception as e:                       # noqa: BLE001 - one bad sdist, not the run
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
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("PYPI_JOBS", "6")))
    # Two kinds of "produced no rows", recorded separately so the load can tell them apart
    # from a failure. `--gone` is a sdist the file host no longer serves; `--empty` is one
    # that downloaded cleanly and contained nothing. Both are normal in small numbers and
    # neither means the load is short - what means that is an index entry in neither list
    # and in no table.
    ap.add_argument("--gone")
    ap.add_argument("--empty")
    a = ap.parse_args()

    work = [json.loads(l) for l in open(a.manifest, encoding="utf-8") if l.strip()]
    sink = package_lines.Sink(a.lines, a.files)
    gone_fh = open(a.gone, "a", encoding="utf-8") if a.gone else None
    empty_fh = open(a.empty, "a", encoding="utf-8") if a.empty else None
    done = files = lines = bad = gone = empty = 0
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as pool:
            futures = {pool.submit(one, w, sink): w for w in work}
            for fut in concurrent.futures.as_completed(futures):
                proj = futures[fut]
                nf, nl, err = fut.result()
                done += 1
                if err.startswith("GONE "):
                    gone += 1
                    if gone_fh:
                        gone_fh.write("%s\t%s\n" % (proj["name"], proj["version"]))
                elif err:
                    bad += 1
                    if bad <= 50:
                        print("  %s" % err, file=sys.stderr)
                elif nf == 0:
                    empty += 1
                    if empty_fh:
                        empty_fh.write("%s\t%s\n" % (proj["name"], proj["version"]))
                files += nf
                lines += nl
    finally:
        sink.close()
        for fh in (gone_fh, empty_fh):
            if fh:
                fh.close()
    print("%d projects, %d files, %d lines, %d gone, %d empty, %d with problems"
          % (done, files, lines, gone, empty, bad), file=sys.stderr)


if __name__ == "__main__":
    main()
