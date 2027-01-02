#!/usr/bin/env python3
"""Download a chunk of CPAN distributions and turn them into rows.

    fetch.py --manifest chunk.jsonl --lines lines.jsonl --files files.jsonl --jobs 6

One archive per distribution, unlike Debian's two or three, so this is the simplest shape the
shared machinery takes. The writer, the buffering and the extraction are all lib/package-lines.py.

CPAN IS NOT ALL TAR. 44,049 of its 44,619 archives are .tar.gz, 381 .tgz, 180 .zip and nine
.tar.bz2. The tars stream straight out of the HTTP response; the zips cannot, because a zip's
index is at the end of the file and reading one means seeking, so those are read into memory
first. 180 archives of a few megabytes each is a price worth paying to not drop them.

CPAN_MIRROR is cpan.metacpan.org, which is a CDN-backed mirror the MetaCPAN project runs for
exactly this - automated clients. The volunteer mirrors listed at cpan.org are not for pulling
the whole network through, and www.cpan.org redirects to one of them.
"""
import argparse
import concurrent.futures
import importlib.util
import io
import json
import os
import re
import sys
import tarfile
import time
import urllib.error
import urllib.request

_spec = importlib.util.spec_from_file_location(
    "package_lines",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib", "package-lines.py"))
package_lines = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(package_lines)

UA = os.environ.get("CPAN_UA", "ClickHouse public datasets (datasets@clickhouse.com)")
MIRROR = os.environ.get("CPAN_MIRROR", "https://cpan.metacpan.org")
# Asked when the first refuses a file. cpan.metacpan.org answered 403, then 503, for
# Text-Tabs+Wrap-2024.001.tar.gz and nothing else, and that one file failed the whole update.
FALLBACK = os.environ.get("CPAN_FALLBACK_MIRROR", "https://www.cpan.org")
MAX_BYTES = int(os.environ.get("CPAN_MAX_FILE_BYTES", str(1 << 20)))
package_lines.FLUSH_BYTES = int(os.environ.get("CPAN_FLUSH_BYTES", str(8 << 20)))


def open_url(url, attempts=4):
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            return urllib.request.urlopen(req, timeout=300)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None                      # deleted between the index and now
            last = e
        except Exception as e:                   # noqa: BLE001
            last = e
        time.sleep(2 ** i)
    if url.startswith(MIRROR + "/") and FALLBACK and FALLBACK != MIRROR:
        return open_url(FALLBACK + url[len(MIRROR):], attempts)
    raise RuntimeError("%s: %s" % (url, last))


def single_file(url, path, name, version, buf):
    """Some CPAN "archives" are not archives: a lone gzipped .pm file.

    AuthenIMAP.pm.gz and Ref.pm.gz are exactly what they look like - one Perl module, gzipped,
    uploaded before distributions were the universal unit. tar refuses them with "invalid header"
    or "truncated header", and the first version of this loader dropped 31 of them as failures.
    They are real Perl source and belong in the corpus, under the name the archive has minus its
    compression suffix.

    The stream has already been consumed by the time tar gives up, so this refetches. Thirty-one
    extra requests against forty-four thousand.
    """
    resp = open_url(url)
    if resp is None:
        return 0, 0
    try:
        comp = package_lines.compression_of(path)
        raw = resp.read()
        if comp:
            raw = package_lines.DECOMPRESSORS[comp](io.BytesIO(raw)).read()
    finally:
        resp.close()
    member = re.sub(r"\.(gz|bz2|xz|lzma|tgz)$", "", path.rsplit("/", 1)[-1])
    row = {"distribution": name, "version": version, "path": member, "size": len(raw),
           "language": package_lines.language_of(member), "lines": 0, "skipped": ""}
    if len(raw) > MAX_BYTES:
        row["skipped"] = "too_large"
    elif b"\x00" in raw:
        row["skipped"] = "binary"
    else:
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            row["skipped"] = "not_utf8"
        else:
            parts = text.replace("\r\n", "\n").split("\n")
            if parts and parts[-1] == "":
                parts.pop()
            for i, line in enumerate(parts, 1):
                buf.add_line(json.dumps(
                    {"distribution": name, "version": version, "path": member,
                     "line_number": i, "line": line},
                    ensure_ascii=False, separators=(",", ":")) + "\n")
            row["lines"] = len(parts)
    buf.add_file(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    return 1, row["lines"]


def one(dist, sink):
    name, version, path = dist["distribution"], dist["version"], dist["path"]
    buf = package_lines.Buffer(sink)
    n_files = n_lines = 0
    url = "%s/authors/id/%s" % (MIRROR, path)
    resp = open_url(url)
    if resp is None:
        return 0, 0, "%s: gone from the mirror" % name
    try:
        if path.lower().endswith(".zip"):
            stream, allow_zip, comp = io.BytesIO(resp.read()), True, None
        else:
            stream, allow_zip, comp = resp, False, package_lines.compression_of(path)
        wrapper = package_lines.Wrapper(1)
        for raw, size, data in package_lines.members(stream, MAX_BYTES,
                                                     allow_zip=allow_zip, compression=comp):
            p = wrapper(raw)
            if not p or p.endswith("/"):
                continue
            row = {"distribution": name, "version": version, "path": p, "size": int(size),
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
                            {"distribution": name, "version": version, "path": p,
                             "line_number": i, "line": line},
                            ensure_ascii=False, separators=(",", ":")) + "\n")
                    row["lines"] = len(parts)
                    n_lines += len(parts)
            n_files += 1
            buf.add_file(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    except tarfile.ReadError as e:
        # Not a tar at all. If nothing was read yet it is a bare gzipped file; if the archive
        # broke part way through it is damaged and the package is dropped whole.
        buf.discard()
        if n_files:
            return 0, 0, "%s: %s part way through (nothing written; refetched next run)" % (name, e)
        resp.close()
        buf = package_lines.Buffer(sink)
        try:
            n_files, n_lines = single_file(url, path, name, version, buf)
        except Exception as e2:                  # noqa: BLE001
            buf.discard()
            return 0, 0, "%s: not a tar, and not readable as one file either: %s" % (name, e2)
        buf.commit()
        return n_files, n_lines, ""
    except Exception as e:                       # noqa: BLE001 - one bad archive, not the run
        buf.discard()
        return 0, 0, "%s: %s (nothing of it written; the next run refetches it)" % (name, e)
    finally:
        try:
            resp.close()
        except Exception:                        # noqa: BLE001 - already closed above
            pass
    buf.commit()
    return n_files, n_lines, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--lines", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--jobs", type=int, default=int(os.environ.get("CPAN_JOBS", "6")))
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
    print("%d distributions, %d files, %d lines, %d with problems"
          % (done, files, lines, bad), file=sys.stderr)


if __name__ == "__main__":
    main()
