#!/usr/bin/env python3
"""Lists the PhenoCam v3 imagery bundles NASA's ORNL DAAC holds, from CMR (public, no login).

    daac_granules.py  >  <site>\t<YYYY-MM>\t<bytes>\t<sha256>\t<url>

One line per site-month tar.gz of the collection "PhenoCam Dataset v3.0: Digital Camera Imagery"
(doi:10.3334/ORNLDAAC/2364, CMR C3446198161-ORNL_CLOUD). The last line on stderr is the count.
"""
import json
import re
import sys
import urllib.request

COLLECTION = "C3446198161-ORNL_CLOUD"
URL = ("https://cmr.earthdata.nasa.gov/search/granules.umm_json"
       f"?collection_concept_id={COLLECTION}&page_size=2000")
UA = "ClickHouse public datasets (datasets@clickhouse.com)"
name_re = re.compile(r"^Phenocam_Images_V3\.(.+)_(\d{4})_(\d{2})\.tar\.gz$")

search_after, n = None, 0
while True:
    req = urllib.request.Request(URL, headers={"User-Agent": UA})
    if search_after:
        req.add_header("CMR-Search-After", search_after)
    with urllib.request.urlopen(req, timeout=300) as r:
        search_after = r.headers.get("CMR-Search-After")
        items = json.load(r)["items"]
    if not items:
        break
    for it in items:
        u = it["umm"]
        m = name_re.match(u.get("GranuleUR", ""))
        if not m:
            print(f"not a bundle name: {u.get('GranuleUR')}", file=sys.stderr)
            continue
        files = u.get("DataGranule", {}).get("ArchiveAndDistributionInformation", [])
        if len(files) != 1 or files[0].get("Checksum", {}).get("Algorithm") != "SHA-256":
            print(f"no single SHA-256 file: {u['GranuleUR']}", file=sys.stderr)
            continue
        url = next((l["URL"] for l in u.get("RelatedUrls", [])
                    if l.get("Type") == "GET DATA" and l["URL"].startswith("https://")), "")
        if not url:
            print(f"no https URL: {u['GranuleUR']}", file=sys.stderr)
            continue
        print(f"{m.group(1)}\t{m.group(2)}-{m.group(3)}\t{files[0]['SizeInBytes']}\t"
              f"{files[0]['Checksum']['Value']}\t{url}")
        n += 1
    if not search_after:
        break
print(f"{n} bundles", file=sys.stderr)
