#!/usr/bin/env python3
"""List the published data packages of the Movebank Data Repository as TSV on stdout.

The repository is DSpace 7. Its two collections are "Data packages" - the deposits that actually carry
CSV files, each with a DOI and a license - and "MoveApps Workflows", which does not. The 2000-odd other
items in the repository are study *descriptions* pointing back at movebank.org with no files attached,
so the search is scoped to the data-package collection.

Emits: study_id, title, doi, handle, license, license_uri, authors, subjects, issued, csv_url, csv_name
(one line per tracking CSV; arrays are pipe-separated).
"""
import json, sys, urllib.request, urllib.error

BASE = "https://datarepository.movebank.org/server/api"
PACKAGES = "e1ae0743-5f80-4700-b21f-0535a10daee9"

def get(url, tries=5):
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(url, timeout=120) as r:
                return json.load(r)
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError):
            if attempt == tries - 1:
                raise
    return None

def first(md, key, default=""):
    return md.get(key, [{}])[0].get("value", default) if key in md else default

def all_of(md, key):
    return [v["value"] for v in md.get(key, [])]

def main():
    page, out = 0, sys.stdout
    while True:
        d = get(f"{BASE}/discover/search/objects?dsoType=item&scope={PACKAGES}&size=50&page={page}")
        result = d["_embedded"]["searchResult"]
        objects = result["_embedded"]["objects"]
        if not objects:
            break
        for entry in objects:
            item = entry["_embedded"]["indexableObject"]
            md = item["metadata"]
            handle = first(md, "dc.identifier.uri")
            study_id = handle.rsplit("/", 1)[-1] or item["uuid"]
            row = [
                study_id, item["name"], first(md, "dc.identifier.doi"), handle,
                first(md, "dc.rights"), first(md, "dc.rights.uri"),
                "|".join(all_of(md, "dc.contributor.author")),
                "|".join(sorted(set(all_of(md, "dc.subject")))),
                first(md, "dc.date.issued")[:10],
            ]
            try:
                bundles = get(f"{BASE}/core/items/{item['uuid']}/bundles")["_embedded"]["bundles"]
            except Exception:
                continue
            for bundle in bundles:
                for bit in get(bundle["_links"]["bitstreams"]["href"])["_embedded"]["bitstreams"]:
                    name = bit["name"]
                    # The tracking data; every package also ships a reference-data CSV describing the
                    # animals and tags, and a README, which are not events.
                    if not name.lower().endswith(".csv") or "reference" in name.lower():
                        continue
                    out.write("\t".join(row + [bit["_links"]["content"]["href"], name]) + "\n")
        page += 1
        if page >= result["page"]["totalPages"]:
            break

main()
