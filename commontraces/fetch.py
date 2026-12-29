#!/usr/bin/env python3
"""Downloads traces, as listed in an index, into a directory.

    fetch.py <index.jsonl> <dir>

A trace never changes under its address, so a file that is already there is kept. A new one has to be
as long as the index says; its gzip checksum covers the rest. (The names of the files look like SHA-256,
but they are not the hash of the text, compressed or not.) Exits with 1 when a trace could not be fetched.
"""
import concurrent.futures
import gzip
import http.client
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import zlib

PREFIX = "https://files.commontraces.org/traces/"
WORKERS = 8  # what commontraces.org/download-data itself suggests
NAME = re.compile(r"[0-9a-f]{2}/([0-9a-f]{64})\.jsonl\.gz")


def fetch(trace, target):
    url = trace["file"]
    m = NAME.fullmatch(url.removeprefix(PREFIX))
    if not url.startswith(PREFIX) or not m:
        return f"unexpected address: {url!r}"
    path = os.path.join(target, m[1] + ".jsonl")
    if os.path.exists(path):
        return None
    error = None
    for attempt in range(5):
        if attempt:
            time.sleep(5 * 2 ** attempt)
        try:
            request = urllib.request.Request(url, headers={
                "Accept-Encoding": "gzip", "User-Agent": "clickhouse-public-datasets"})
            with urllib.request.urlopen(request, timeout=120) as response:
                body = response.read()
                if response.headers.get("Content-Encoding") == "gzip" or body[:2] == b"\x1f\x8b":
                    body = gzip.decompress(body)
            if len(body) != trace["bytes"]:
                error = f"{len(body)} bytes, and the index says {trace['bytes']}"
                continue
            with open(path + ".tmp", "wb") as f:
                f.write(body)
            os.rename(path + ".tmp", path)
            return None
        except urllib.error.HTTPError as e:
            error = f"HTTP {e.code}"
            if e.code in (404, 410):  # taken down after the index was written
                return error
        except (OSError, EOFError, http.client.HTTPException, zlib.error) as e:
            error = repr(e)
    return error


def main(index, target):
    with open(index, encoding="utf-8") as f:
        traces = [json.loads(line) for line in f]
    failed = 0
    with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
        for trace, error in zip(traces, pool.map(lambda t: fetch(t, target), traces)):
            if error:
                failed += 1
                print(f"{trace['id']}: {error}", file=sys.stderr)
    print(f"{len(traces) - failed} of {len(traces)} traces are there", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main(*sys.argv[1:])
