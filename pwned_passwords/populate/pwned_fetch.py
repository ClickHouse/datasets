#!/usr/bin/env python3
"""Fetch a range of Pwned Passwords hash prefixes and write "hash<TAB>count" to stdout.

The API is k-anonymous: you ask for a five-hex-character prefix and get back every suffix under it with
its breach count, so the whole corpus is 16^5 = 1,048,576 requests and no password ever leaves the
service. Threads rather than processes, and one writer, so nothing interleaves.

Usage: pwned_fetch.py <first prefix, hex> <count of prefixes>
"""
import concurrent.futures as cf, sys, urllib.request, urllib.error

UA = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
API = "https://api.pwnedpasswords.com/range/"

def fetch(prefix):
    req = urllib.request.Request(API + prefix, headers={"User-Agent": UA, "Add-Padding": "false"})
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return prefix, r.read().decode("ascii", "replace")
        except (urllib.error.URLError, TimeoutError, OSError):
            if attempt == 5:
                raise
    return prefix, ""

def main():
    start, n = int(sys.argv[1], 16), int(sys.argv[2])
    prefixes = ["%05X" % i for i in range(start, start + n)]
    out = sys.stdout
    with cf.ThreadPoolExecutor(max_workers=int(sys.argv[3]) if len(sys.argv) > 3 else 48) as pool:
        for prefix, body in pool.map(fetch, prefixes):
            for line in body.splitlines():
                suffix, _, count = line.partition(":")
                if len(suffix) == 35 and count:
                    # A count of 0 marks a padding entry when Add-Padding is on; it is not a real hash.
                    if count != "0":
                        out.write(prefix + suffix + "\t" + count + "\n")

main()
