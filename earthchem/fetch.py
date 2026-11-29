#!/usr/bin/env python3
"""Reads one shard of PetDB 2.0 from the EarthChem API and writes it as two JSONEachRow files.

    fetch.py count                      -> prints the API's own count of analyses (approximate)
    fetch.py shard <prefix> <outdir>    -> <outdir>/analyses.jsonl, <outdir>/values.jsonl,
                                           and prints "<analyses> <values> <requests>"

The API (https://api.earthchem.org/v5/search/results) pages through every analysis ("batch")
in batchId order with a cursor: `afterKey=<batchId>` returns the batches after that one. A
batchId is 32 hex digits, so a shard is a hex prefix: start the cursor at the prefix itself
(which sorts before every id that begins with it) and stop at the first batch that does not
begin with it. Shards are independent, so a few can run at once.

Exit status: 0 done; 2 the API refused us (HTTP 403/429) - the caller stops everything;
1 anything else, after retries.

Only the standard library, and nothing from the current directory: run it with `python3 -I`.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get("EARTHCHEM_API", "https://api.earthchem.org/v5/search/results")
UA = "ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
# One request answers in ~13 s whatever its size (the time is the query, not the transfer), and
# the gateway gives up at 30 s: 5,000 took 23 s, 10,000 a 504. A shard of two hex digits is about
# 2,950 batches, so 4,000 reads most shards in one request.
PAGE = int(os.environ.get("EARTHCHEM_PAGE", "4000"))


class Blocked(Exception):
    pass


def get(url):
    last = None
    for attempt in range(6):
        req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (403, 429):
                raise Blocked(f"HTTP {e.code} from {url}")
            last = f"HTTP {e.code}"
        except Exception as e:  # timeouts, resets, truncated JSON
            last = repr(e)
        time.sleep(10 * (attempt + 1))
    raise RuntimeError(f"{url}: {last}")


def s(v):
    """A string column: None becomes '' and anything else its text."""
    if v is None:
        return ""
    return v if isinstance(v, str) else str(v)


def f(v):
    if v is None or v == "":
        return None
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def analysis_row(b):
    geom = b.get("sampleGeometry") or {}
    coords = geom.get("coordinates") if geom.get("type") == "point" else None
    authors = sorted(b.get("citationAuthors") or [], key=lambda a: a.get("sequence") or 0)
    idents = b.get("citationIdentifiers") or []
    doi = next((i.get("identifier") for i in idents if i.get("identifierType") == "DOI"), "")
    raw = {k: v for k, v in b.items() if k != "variables"}
    return {
        "batch_id": b["batchId"],
        "data_source": s(b.get("dataSource")),
        "analysis_type": s(b.get("analysisType")),
        "analyzed_material": s(b.get("analyzedMaterialName")),
        "mineral_name": s(b.get("mineralName")),
        "method_code": s(b.get("methodCode")),
        "method_name": s(b.get("methodName")),
        "laboratory": s(b.get("laboratory")),
        "analysis_description": s(b.get("analysisActionDescription")),
        "analysis_comment": s(b.get("analysisComment")),
        "calc_avg": s(b.get("calcAvg")),
        "number_of_replicates": s(b.get("numberOfReplicates")),
        "spot_id": s(b.get("spotId")),
        "grain": s(b.get("grain")),
        "mineral_size": s(b.get("mineralSize")),
        "inclusion_type": s(b.get("inclusionType")),
        "inclusion_mineral": s(b.get("inclusionMineral")),
        "inclusion_size": s(b.get("inclusionSize")),
        "host_mineral": s(b.get("hostMineral")),
        "heated": s(b.get("heated")),
        "temperature": s(b.get("temperature")),
        "tephra_name": s(b.get("tephraName")),
        "tephra_volcano_source": s(b.get("tephraVolcanoSource")),
        "tephra_volcano_number": s(b.get("tephraVolcanoNumber")),
        "variables": [s(x) for x in (b.get("batchVariables") or [])],
        "value_count": len(b.get("variables") or []),
        "sample_id": s(b.get("sampleId")),
        "sample_num": b.get("sampleNum"),
        "sample_code": s(b.get("sampleCode")),
        "sample_name": s(b.get("sampleName")),
        "root_parent": s(b.get("rootParent")),
        "sample_material_code": s(b.get("sampleMaterialCode")),
        "sample_material": s(b.get("sampleMaterialName")),
        "rock_class": s(b.get("sampleRockClass")),
        "rock_type": s(b.get("sampleRockType")),
        "rock_texture": s(b.get("sampleRockTexture")),
        "taxon": s(b.get("sampleTaxon")),
        "taxons": [{"name": s(t.get("name")), "type": s(t.get("type"))} for t in (b.get("sampleTaxons") or [])],
        "geologic_settings": [s(x) for x in (b.get("sampleGeologicSettings") or [])],
        "geo_features": [{"name": s(t.get("name")), "type": s(t.get("type"))} for t in (b.get("sampleGeoFeatures") or [])],
        "geologic_age": s(b.get("sampleGeologicAgeAge")),
        "expedition": s(b.get("sampleExpedition")),
        "sample_comment": s(b.get("sampleComment")),
        "sample_identifiers": [s(x) for x in (b.get("sampleIdentifiers") or [])],
        "longitude": f(coords[0]) if coords else None,
        "latitude": f(coords[1]) if coords else None,
        "dataset_num": b.get("datasetNum"),
        "dataset_code": s(b.get("datasetCode")),
        "dataset_title": s(b.get("datasetTitle")),
        "citation_id": s(b.get("citationId")),
        "citation_num": b.get("citationNum"),
        "citation_code": s(b.get("citationCode")),
        "citation_title": s(b.get("citationTitle")),
        "citation_authors": [s(a.get("fullName")) for a in authors],
        "citation_journal": s(b.get("citationContainerTitle")),
        "citation_volume": s(b.get("citationVolume")),
        "citation_issue": s(b.get("citationIssue")),
        "citation_pages": s(b.get("citationPages")),
        "citation_year": b.get("citationPublicationYear"),
        "citation_doi": s(doi),
        "raw": json.dumps(raw, ensure_ascii=False, sort_keys=True),
    }


def value_rows(b, a):
    for i, v in enumerate(b.get("variables") or []):
        yield {
            "batch_id": a["batch_id"],
            "position": i,
            "variable": s(v.get("variable")),
            "variable_group": s(v.get("variableGroup")),
            "value": f(v.get("valueMeas")),
            "value_text": s(v.get("value")),
            "unit": s(v.get("unit")),
            "display_value": f(v.get("displayValue")),
            "display_unit": s(v.get("displayUnit")),
            "stdev_value": f(v.get("stdevValue")),
            "stdev_type": s(v.get("stdevType")),
            "stdev_unit": s(v.get("stdevUnit")),
            "method_code": s(v.get("methodCode")),
            "method_name": s(v.get("methodName")),
            "laboratory": s(v.get("laboratory")),
            "comment": s(v.get("analysisComment")),
            "sample_id": a["sample_id"],
            "sample_num": a["sample_num"],
            "data_source": a["data_source"],
            "analysis_type": a["analysis_type"],
            "analyzed_material": a["analyzed_material"],
            "mineral_name": a["mineral_name"],
            "rock_class": a["rock_class"],
            "longitude": a["longitude"],
            "latitude": a["latitude"],
        }


def count():
    d = get(f"{API}?size=1")
    print(int(d["count"]))


def shard(prefix, outdir):
    os.makedirs(outdir, exist_ok=True)
    na = nv = req = 0
    after = prefix
    seen = set()
    with open(os.path.join(outdir, "analyses.jsonl.tmp"), "w") as fa, \
         open(os.path.join(outdir, "values.jsonl.tmp"), "w") as fv:
        while True:
            d = get(f"{API}?size={PAGE}&afterKey={after}")
            req += 1
            if d.get("status") != "success":
                raise RuntimeError(f"status {d.get('status')!r} for afterKey={after}")
            data = d.get("data") or []
            past = False
            for b in data:
                bid = b.get("batchId") or ""
                if not bid.startswith(prefix):
                    if bid > prefix:
                        past = True
                        break
                    raise RuntimeError(f"batch {bid} sorts before shard {prefix}: the cursor is not in batchId order")
                if bid in seen:
                    raise RuntimeError(f"batch {bid} returned twice")
                seen.add(bid)
                a = analysis_row(b)
                fa.write(json.dumps(a, ensure_ascii=False) + "\n")
                na += 1
                for v in value_rows(b, a):
                    fv.write(json.dumps(v, ensure_ascii=False) + "\n")
                    nv += 1
            if past or len(data) < PAGE:
                break
            nxt = (d.get("afterKey") or {}).get("batchId")
            if not nxt or nxt <= after:
                raise RuntimeError(f"cursor did not advance past {after}")
            after = nxt
    for n in ("analyses", "values"):
        os.replace(os.path.join(outdir, n + ".jsonl.tmp"), os.path.join(outdir, n + ".jsonl"))
    print(na, nv, req)


def main():
    try:
        if sys.argv[1] == "count":
            count()
        elif sys.argv[1] == "shard":
            shard(sys.argv[2].lower(), sys.argv[3])
        else:
            raise SystemExit(__doc__)
    except Blocked as e:
        print(f"blocked: {e}", file=sys.stderr)
        sys.exit(2)
    except Exception as e:
        print(f"failed: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
