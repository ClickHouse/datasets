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
import shutil
import sys
import tempfile
import threading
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
# How much JSON a worker may hold before it writes. THE NUMBER THAT STOPS THE OOM KILLER.
#
# The first version built a whole source package's rows in memory and handed them back through
# `pool.map`, which also holds every finished result until the one before it has been consumed.
# Debian has source packages whose text expands to tens of gigabytes of JSONEachRow - linux,
# chromium, libreoffice - so six workers plus a queue of finished giants is not bounded by
# anything. Chunk 52 was Killed after 977 million lines.
#
# Now a worker flushes to the shared file whenever it is holding this much, and the futures carry
# nothing but counters.
FLUSH_BYTES = int(os.environ.get("DEB_FLUSH_BYTES", str(8 << 20)))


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


class Sink:
    """The two output files, shared by every worker, written under one lock.

    Writes arrive in whatever order the workers finish, which does not matter: ClickHouse sorts
    by the table's key on insert, and these are JSONEachRow rows with every key on them.
    """

    def __init__(self, lines_path, files_path):
        # errors="replace" is insurance, not the fix: safe_path() already repairs the member
        # names that are not valid UTF-8. But a chunk dying on one unencodable character after
        # downloading a gigabyte is a bad trade, and a replacement character in a path is a far
        # better outcome than losing the chunk.
        self.lines = open(lines_path, "w", encoding="utf-8", errors="replace")
        self.files = open(files_path, "w", encoding="utf-8", errors="replace")
        self.lock = threading.Lock()

    def write(self, lines_text, files_text):
        with self.lock:
            if lines_text:
                self.lines.write(lines_text)
            if files_text:
                self.files.write(files_text)

    def write_streams(self, lines_fh, files_fh):
        with self.lock:
            shutil.copyfileobj(lines_fh, self.lines)
            shutil.copyfileobj(files_fh, self.files)

    def close(self):
        self.lines.close()
        self.files.close()


class Buffer:
    """One package's rows, bounded in memory and ALL-OR-NOTHING into the Sink.

    Both halves of that matter and they pull against each other. Holding a whole source package
    in memory is what the OOM killer objected to; writing it to the shared output as it goes is
    what left robotraconteur half loaded when the connection reset in the middle of its upstream
    tarball - 923 files of 1,783, no error that the resume could act on, because the chunk it was
    in still succeeded.

    So the overflow goes to a temporary file of this package's own, and nothing reaches the
    shared output until the package is finished. A package that fails is discarded whole and the
    resume refetches it, which is the behaviour the chunk-level atomicity was always assumed to
    give and did not.
    """

    def __init__(self, sink):
        self.sink = sink
        self.lines = []
        self.files = []
        self.size = 0
        self.spill_lines = None
        self.spill_files = None

    def _spill(self):
        if self.spill_lines is None:
            self.spill_lines = tempfile.TemporaryFile(mode="w+", encoding="utf-8",
                                                      errors="replace")
            self.spill_files = tempfile.TemporaryFile(mode="w+", encoding="utf-8",
                                                      errors="replace")
        self.spill_lines.write("".join(self.lines))
        self.spill_files.write("".join(self.files))
        self.lines = []
        self.files = []
        self.size = 0

    def add_line(self, text):
        self.lines.append(text)
        self.size += len(text)
        if self.size >= FLUSH_BYTES:
            self._spill()

    def add_file(self, text):
        self.files.append(text)
        self.size += len(text)

    def commit(self):
        """The package is complete: hand everything to the shared output, in one lock."""
        if self.spill_lines is None:
            self.sink.write("".join(self.lines), "".join(self.files))
        else:
            self._spill()
            self.spill_lines.seek(0)
            self.spill_files.seek(0)
            self.sink.write_streams(self.spill_lines, self.spill_files)
        self.discard()

    def discard(self):
        """The package failed: nothing of it reaches the output."""
        for fh in (self.spill_lines, self.spill_files):
            if fh is not None:
                fh.close()
        self.spill_lines = self.spill_files = None
        self.lines = []
        self.files = []
        self.size = 0


def emit(buf, package, version, archive, path, size, data):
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
                buf.add_line(json.dumps(
                    {"package": package, "version": version, "archive": archive,
                     "path": path, "line_number": i, "line": line},
                    ensure_ascii=False, separators=(",", ":")) + "\n")
            row["lines"] = len(parts)
    buf.add_file(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    return row["lines"]


def one(pkg, sink):
    name, version, directory = pkg["package"], pkg["version"], pkg["directory"]
    buf = Buffer(sink)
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
                for raw, size, data in package_lines.members(
                        resp, MAX_BYTES, allow_zip=False,
                        compression=package_lines.compression_of(a["name"])):
                    p = package_lines.strip(raw, a["strip"])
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
    sink = Sink(a.lines, a.files)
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
