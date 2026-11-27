#!/usr/bin/env python3
"""rangecat.py <url> - write the body of <url> to stdout, resuming with HTTP Range after a dropped
connection, so a multi-hour stream survives the server closing it.

Why: `curl --retry` cannot resume a transfer that is being written to a pipe. On a dropped
connection it either gives up (UniProt TrEMBL, 2026-11-27: "SSL_read: unexpected eof" after four
hours and 132 million entries) or starts again from byte 0 into the same pipe, which the
decompressor sees as corrupt data ("invalid distance too far back", 1000 Genomes chr10).

Each reconnection asks for bytes=<offset>- and accepts only a 206 whose Content-Range starts at that
offset, from the same file: a changed ETag or Last-Modified stops the stream rather than splicing
two versions. The stream ends when Content-Length bytes have been written. Exit status: 0 on a
complete body, 1 on any failure (with the reason on stderr), and 1 quietly if the reader goes away.

Environment: RANGECAT_UA (User-Agent), RANGECAT_TRIES (consecutive failures without progress
before giving up, default 12), RANGECAT_TIMEOUT (socket read timeout, seconds, default 300).
"""
import os
import sys
import time
import urllib.error
import urllib.request

CHUNK = 1 << 20


def log(msg):
    sys.stderr.write(f"rangecat: {msg}\n")
    sys.stderr.flush()


def main():
    if len(sys.argv) != 2:
        log("usage: rangecat.py <url>")
        return 2
    url = sys.argv[1]
    ua = os.environ.get("RANGECAT_UA", "rangecat")
    tries = int(os.environ.get("RANGECAT_TRIES", "12"))
    timeout = float(os.environ.get("RANGECAT_TIMEOUT", "300"))
    out = sys.stdout.buffer

    offset = 0
    total = None
    identity = None      # (ETag, Last-Modified) of the first response
    failures = 0
    while True:
        headers = {"User-Agent": ua}
        if offset > 0:
            headers["Range"] = f"bytes={offset}-"
        progressed = False
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=timeout) as r:
                ident = (r.headers.get("ETag"), r.headers.get("Last-Modified"))
                if offset == 0:
                    if r.status != 200:
                        log(f"{url}: HTTP {r.status}")
                        return 1
                    identity = ident
                    cl = r.headers.get("Content-Length")
                    total = int(cl) if cl is not None else None
                else:
                    cr = r.headers.get("Content-Range", "")
                    if r.status != 206 or not cr.startswith(f"bytes {offset}-"):
                        log(f"{url}: asked to resume at {offset}, got HTTP {r.status} {cr!r}")
                        return 1
                    if ident != identity:
                        log(f"{url}: the file changed while it was being read ({identity} -> {ident})")
                        return 1
                while True:
                    buf = r.read(CHUNK)
                    if not buf:
                        break
                    try:
                        out.write(buf)
                    except BrokenPipeError:
                        return 1
                    offset += len(buf)
                    progressed = True
            if total is None or offset == total:
                try:
                    out.flush()
                except BrokenPipeError:
                    return 1
                return 0
            err = f"connection ended at byte {offset} of {total}"
        except urllib.error.HTTPError as e:
            if e.code < 500 and e.code not in (408, 429):
                log(f"{url}: HTTP {e.code}")
                return 1
            err = f"HTTP {e.code}"
        except BrokenPipeError:
            return 1
        except Exception as e:   # resets, TLS EOFs, timeouts, IncompleteRead
            err = f"{type(e).__name__}: {e}"
        if total is None and offset > 0:
            log(f"{url}: {err}, and with no Content-Length the stream cannot be resumed")
            return 1
        failures = 0 if progressed else failures + 1
        if failures >= tries:
            log(f"{url}: giving up after {tries} attempts without progress: {err}")
            return 1
        delay = min(300, 5 * 2 ** failures)
        log(f"{url}: {err}; resuming at byte {offset} in {delay} s")
        time.sleep(delay)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(1)
