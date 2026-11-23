#!/usr/bin/env python3
"""Download a chunk of gems and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 6

A .gem IS A TAR OF THREE FILES, not an archive of the source. The outer tar holds metadata.gz,
data.tar.gz and checksums.yaml.gz; the code is inside data.tar.gz. So this reads the outer tar
to find that member, then reads it as an archive of its own - the only nested case in this
collection.

Two consequences. The outer member has to be read whole, because a tar inside a tar cannot be
streamed through the shared reader, so RUBYGEMS_MAX_GEM_BYTES caps what will be held in memory.
And the inner tar has NO WRAPPING DIRECTORY - a gem unpacks flat, lib/foo.rb at the top - so
nothing is stripped from its paths.

RUBYGEMS_MIRROR is rubygems.org itself, which fronts its downloads with a CDN; there is no
separate mirror intended for bulk reads. Six at a time.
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

UA = os.environ.get("RUBYGEMS_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("RUBYGEMS_MIRROR", "https://rubygems.org")
MAX_BYTES = int(os.environ.get("RUBYGEMS_MAX_FILE_BYTES", str(1 << 20)))
MAX_GEM = int(os.environ.get("RUBYGEMS_MAX_GEM_BYTES", str(512 << 20)))
package_lines.FLUSH_BYTES = int(os.environ.get("RUBYGEMS_FLUSH_BYTES", str(8 << 20)))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=300)
        except urllib.error.HTTPError as e:
            if e.code in (403, 404):
                return None
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    raise RuntimeError("%s: %s" % (url, last))


def inner_tar(resp):
    """Pull data.tar.gz out of the outer .gem tar, or None if it is not there."""
    for raw, size, data in package_lines.members(resp, MAX_GEM, allow_zip=False):
        if raw.rsplit("/", 1)[-1] == "data.tar.gz":
            return data                          # None when it exceeded MAX_GEM
    return None


def one(gem, sink):
    name, version = gem["name"], gem["version"]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    url = "%s/downloads/%s-%s.gem" % (MIRROR, name, version)
    resp = open_url(url)
    if resp is None:
        return 0, 0, "%s %s: not downloadable" % (name, version)
    try:
        data_tar = inner_tar(resp)
        if data_tar is None:
            return 0, 0, "%s %s: no data.tar.gz under %d bytes" % (name, version, MAX_GEM)
        # No wrapper: a gem unpacks flat.
        wrapper = package_lines.Wrapper(0)
        for raw, size, data in package_lines.members(io.BytesIO(data_tar), MAX_BYTES,
                                                     allow_zip=False, compression="gz"):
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
    except Exception as e:                       # noqa: BLE001 - one bad gem, not the run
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
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("RUBYGEMS_JOBS", "6")))
    # Gems that downloaded cleanly and contained nothing. About 1% of RubyGems is published
    # with an empty data.tar.gz - squatted names, abandoned first publishes - and without
    # recording them the load cannot tell "upstream is empty" from "we failed to read it",
    # which is the whole point of checking the output against the index.
    ap.add_argument("--empty")
    a = ap.parse_args()

    work = [json.loads(l) for l in open(a.manifest, encoding="utf-8") if l.strip()]
    sink = package_lines.Sink(a.lines, a.files)
    empty_fh = open(a.empty, "a", encoding="utf-8") if a.empty else None
    done = files = lines = bad = empty = 0
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=a.jobs) as pool:
            futures = {pool.submit(one, w, sink): w for w in work}
            for fut in concurrent.futures.as_completed(futures):
                gem = futures[fut]
                nf, nl, err = fut.result()
                done += 1
                if err:
                    bad += 1
                    print("  %s" % err, file=sys.stderr)
                elif nf == 0:
                    empty += 1
                    if empty_fh:
                        empty_fh.write("%s\t%s\n" % (gem["name"], gem["version"]))
                files += nf
                lines += nl
    finally:
        sink.close()
        if empty_fh:
            empty_fh.close()
    print("%d gems, %d files, %d lines, %d empty upstream, %d with problems"
          % (done, files, lines, empty, bad), file=sys.stderr)


if __name__ == "__main__":
    main()
