#!/usr/bin/env python3
"""Pages through one shard of NOMAD's public entries and writes them as JSON lines.

    fetch.py <first char> <next char or ''> <out file> [<limit>]

A shard is every public entry whose entry_id starts at or after <first char> and before <next char>
(byte order, which is what Elasticsearch's keyword range uses). The v1 API's entries/query is
paged with page_after_value over entry_id, so a shard is resumable only from its start; it is
small enough (~300 k entries, ~12 minutes) that this does not matter.

The last line written to stderr is `shard <c>: <rows> rows, api total <n>`, which the caller
checks. Exit status 3 means the server refused us (429/403/401) and the run should stop rather
than burn the remaining shards; anything else non-zero is an ordinary failure of this shard.
"""
import gzip
import json
import os
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get("NOMAD_API", "https://nomad-lab.eu/prod/v1/api/v1")
UA = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
PAGE = int(os.environ.get("NOMAD_PAGE_SIZE", "10000"))

# Every searchable quantity worth a column, plus the material and method sections whole.
# Positions, energies, DOS and band structures are not in the search index; they are in the
# archive, which is out of scope (see README.md).
INCLUDE = [
    "entry_id", "upload_id", "upload_name", "entry_name", "entry_type",
    "entry_create_time", "upload_create_time", "publish_time", "last_processing_time",
    "origin", "main_author.name", "authors.name",
    "datasets.dataset_id", "datasets.dataset_name", "datasets.doi",
    "references", "comment", "mainfile", "parser_name", "domain",
    "external_db", "external_id", "nomad_version", "processed", "with_embargo",
    "results.material.material_id", "results.material.material_name",
    "results.material.chemical_formula_hill", "results.material.chemical_formula_reduced",
    "results.material.chemical_formula_descriptive", "results.material.chemical_formula_anonymous",
    "results.material.elements", "results.material.n_elements",
    "results.material.structural_type", "results.material.dimensionality",
    "results.material.building_block",
    "results.material.symmetry.*",
    "results.method.*",
    "results.properties.available_properties", "results.properties.n_calculations",
    "results.properties.structures.structure_original.n_sites",
    "results.properties.structures.structure_original.cell_volume",
    "results.properties.structures.structure_original.lattice_parameters.*",
    "results.properties.electronic.band_gap.*",
    "results.properties.geometry_optimization.final_energy_difference",
    "results.properties.geometry_optimization.final_force_maximum",
]


class Refused(Exception):
    pass


def post(body):
    data = json.dumps(body).encode()
    delay = 10
    for attempt in range(8):
        req = urllib.request.Request(
            API + "/entries/query", data=data, method="POST",
            headers={"Content-Type": "application/json", "Accept-Encoding": "gzip", "User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=600) as r:
                raw = r.read()
                if r.headers.get("Content-Encoding") == "gzip":
                    raw = gzip.decompress(raw)
                return json.loads(raw)
        except urllib.error.HTTPError as e:
            if e.code in (401, 403, 429):
                raise Refused(f"HTTP {e.code}: {e.read()[:300]!r}")
            if e.code < 500:
                # A 4xx other than those is our request being wrong (a quantity renamed): retrying
                # cannot help, and the message says which.
                raise RuntimeError(f"HTTP {e.code}: {e.read()[:500]!r}")
            err = f"HTTP {e.code}"
        except (urllib.error.URLError, TimeoutError, ConnectionError, OSError, ValueError) as e:
            err = repr(e)
        print(f"retry {attempt + 1} after {err}", file=sys.stderr, flush=True)
        time.sleep(delay)
        delay = min(delay * 2, 300)
    raise RuntimeError("gave up after 8 attempts")


def main():
    first, nxt, out = sys.argv[1], sys.argv[2], sys.argv[3]
    limit = int(sys.argv[4]) if len(sys.argv) > 4 and sys.argv[4] else 0
    rng = {"gte": first}
    if nxt:
        rng["lt"] = nxt
    body = {
        "owner": "public",
        "query": {"entry_id": rng},
        "pagination": {"page_size": min(PAGE, limit) if limit else PAGE, "order_by": "entry_id", "order": "asc"},
        "required": {"include": INCLUDE},
    }
    rows, total, last = 0, None, ""
    with gzip.open(out + ".tmp", "wt", encoding="utf-8", compresslevel=3) as f:
        while True:
            d = post(body)
            total = d["pagination"]["total"]
            for e in d["data"]:
                # Strictly increasing ids: a cursor that went backwards would duplicate rows.
                if e["entry_id"] <= last:
                    raise RuntimeError(f"entry_id went backwards: {e['entry_id']} after {last}")
                last = e["entry_id"]
                f.write(json.dumps(e, ensure_ascii=False, separators=(",", ":")))
                f.write("\n")
                rows += 1
            after = d["pagination"].get("next_page_after_value")
            if not d["data"] or not after or (limit and rows >= limit):
                break
            body["pagination"]["page_after_value"] = after
    os.replace(out + ".tmp", out)
    print(f"shard {first}: {rows} rows, api total {total}", file=sys.stderr, flush=True)


if __name__ == "__main__":
    try:
        main()
    except Refused as e:
        print(f"refused: {e}", file=sys.stderr, flush=True)
        sys.exit(3)
