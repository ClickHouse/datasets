#!/usr/bin/env python3
"""List Planetary Computer's GeoParquet exports of one STAC collection.

    list_exports.py <sas token> <collection> [--all]

Prints one line per file: period_start, file, last_modified (YYYY-MM-DD hh:mm:ss, UTC), size.

An export is a directory `<collection>.parquet/` of files named
`part-<n>_<first datetime>_<last datetime>.parquet`. Planetary Computer writes a new file for a
period each time items are added to it and leaves the old ones in place, so one period can have a
dozen files; each is a superset of the ones before it (checked on Sentinel-1 RTC, June 2026: nine
files, the newest holding every id of the other eight). By default only the newest file of each
period is printed - the one with the latest last datetime in its name.

The period is keyed by the first datetime, not by the part number: part numbers are reused, so
part-0140 is both June and July 2026 of sentinel-1-rtc.
"""
import re
import sys
import urllib.request
import xml.etree.ElementTree as ET
from email.utils import parsedate_to_datetime

ACCOUNT = "https://pcstacitems.blob.core.windows.net/items"
NAME = re.compile(r"/part-\d+_([^_]+)_([^_]+)\.parquet$")


def blobs(token, collection):
    marker = ""
    while True:
        url = (f"{ACCOUNT}?restype=container&comp=list&prefix={collection}.parquet/"
               f"&maxresults=5000&{token}" + (f"&marker={marker}" if marker else ""))
        with urllib.request.urlopen(url, timeout=120) as r:
            root = ET.fromstring(r.read().decode("utf-8-sig"))
        for b in root.iter("Blob"):
            p = b.find("Properties")
            yield (b.findtext("Name"), p.findtext("Last-Modified"), int(p.findtext("Content-Length")))
        marker = root.findtext("NextMarker") or ""
        if not marker:
            return


def main():
    token, collection = sys.argv[1], sys.argv[2]
    every = "--all" in sys.argv[3:]
    rows = []
    for name, lm, size in blobs(token, collection):
        m = NAME.search(name)
        if not m:
            # Something other than a part file in the export directory. Say so rather than guess:
            # a change of naming would otherwise make the loader see an empty collection.
            sys.exit(f"unexpected blob name in {collection}: {name}")
        lm = parsedate_to_datetime(lm).strftime("%Y-%m-%d %H:%M:%S")
        rows.append((m.group(1), m.group(2), name, lm, size))
    if not rows:
        sys.exit(f"no export files for {collection}")
    if not every:
        newest = {}
        for r in rows:
            if r[0] not in newest or (r[1], r[3]) > (newest[r[0]][1], newest[r[0]][3]):
                newest[r[0]] = r
        rows = list(newest.values())
    for start, _, name, lm, size in sorted(rows):
        print(start, name, lm, size, sep="\t")


if __name__ == "__main__":
    main()
