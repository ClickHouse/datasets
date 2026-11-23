#!/usr/bin/env python3
"""Download a chunk of Hackage packages and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 6

The simplest of the package corpora: one gzipped tar per release, at a URL that is entirely
determined by the name and version, with a single `<name>-<version>/` wrapping directory that
`Wrapper` strips. No nested archive as in a .gem, no format zoo as in Debian, no zip fallback
as in CPAN.

Hackage almost never deletes a release, and what it does delete is spam: a package uploaded to
get a link indexed, removed by the admins, still listed in the append-only index and answering
410 Gone at its tarball. Those are counted as problems and skipped. A 404 on anything else
would be a real anomaly, which is why the empty-package bound on this dataset is tight where
the other registries have to tolerate hundreds of routine yanks.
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

UA = os.environ.get("HACKAGE_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("HACKAGE_MIRROR", "https://hackage.haskell.org")
MAX_BYTES = int(os.environ.get("HACKAGE_MAX_FILE_BYTES", str(1 << 20)))
package_lines.FLUSH_BYTES = int(os.environ.get("HACKAGE_FLUSH_BYTES", str(8 << 20)))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=300)
        except urllib.error.HTTPError as e:
            if e.code in (403, 404, 410):
                # 410 Gone is Hackage having REMOVED a release. It is rare and it is almost
                # always spam - packages named after game cheats and the like, uploaded to get
                # a link indexed, then taken down by the admins. The index still lists them
                # because the index is append-only, so the only way to find out is to ask.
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
    stem = "%s-%s" % (name, version)
    url = "%s/package/%s/%s.tar.gz" % (MIRROR, stem, stem)
    resp = None
    try:
        # Inside the try, because a release can be permanently broken on Hackage's side rather
        # than merely absent: hermes-1.3.4.3 answers 500 with "openBinaryFile: does not exist"
        # from its blob store, and will until someone there fixes it. Four retries then a
        # recorded problem, not a dead chunk - one upstream corruption must not stop the load.
        # The guard against a source that has started refusing EVERYTHING is not here; it is
        # the count of index entries that produced no rows, checked in lib.sh before the swap.
        resp = open_url(url)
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
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("HACKAGE_JOBS", "6")))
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
    print("%d packages, %d files, %d lines, %d with problems" % (done, files, lines, bad),
          file=sys.stderr)


if __name__ == "__main__":
    main()
