#!/usr/bin/env python3
"""Turns one GEOROC precompiled CSV file into JSONEachRow for georoc_samples and georoc_values.

    parse.py <csv> <outdir> <compilation> <file name>
        -> <outdir>/samples.jsonl, <outdir>/values.jsonl, <outdir>/references.jsonl
           and prints "<rows> <values> <references> <descriptive headers not known, comma-separated>"

Two layouts, both checked against the files on GRO.data on 2026-11-29:

Rocks (the tectonic-setting compilations, 2026-09):
  - Windows-1252, comma-separated, quoted, lines ending in a bare CR. One header line.
  - One row per sample as GEOROC has merged its analyses. Descriptive columns first (CITATIONS,
    TECTONIC SETTING, LOCATION, LATITUDE MIN, ..., MATERIAL), then one column per quantity, named
    with its unit in brackets (SIO2(WT%), LA(PPM), HE3(AT/G)) or as a ratio (SR87_SR86,
    EPSILON_ND), and UNIQUE_ID last. Some descriptive values are codes: ROCK TYPE VOL/PLU/PER/...,
    MATERIAL WR/GL/MIN/INC, LAND OR SEA SAE/SAQ (spelt out by the file's "Abbreviations" line).
  - Any cell may cite its sources as "[1234]" markers: "BASALT [66] / BASALT [8350]".
  - After the data a line "Abbreviations: ..." and a "References:" section of "[id] text" lines.

Minerals (2024-12) and, as far as it was possible to check, Melt Inclusions:
  - The same encoding and line ends, but CITATION (one paper, "[84] CONRAD M. E. (1997)") instead
    of CITATIONS, the old bracketed headers (LATITUDE (MIN.), DRILLING DEPTH (MIN.), LAND/SEA
    (SAMPLING)), mineral-grain columns (SPOT, CRYSTAL, RIM/CORE (MINERAL GRAINS), GRAIN SIZE,
    PRIMARY/SECONDARY), no UNIQUE_ID, a trailing empty header, and the references after a blank
    line with no heading.

So the data ends at the first line that is not a row of the header's width (a blank line followed
by a reference, or an "Abbreviations"/"References:" line), and a column is a quantity only if its
name says so (a unit in brackets, or a ratio name) and at least half of its non-empty cells in the
file are numbers. The second test is made in a first pass over the file, so a descriptive column
with brackets in its name (RIM/CORE (MINERAL GRAINS)) lands in `attributes`, not among the values.

Only the standard library, nothing from the current directory: run it with `python3 -I`.
"""
import csv
import json
import os
import re
import sys

REF = re.compile(r"\[(\d+)\]")
UNIT = re.compile(r"^(?P<q>.+?)\s*\((?P<u>[^()]*(?:\([^()]*\))?[^()]*)\)$")

# Descriptive headers, by their normalised name (upper case, single spaces), and the column of
# georoc_samples each fills. Anything not here and not a quantity goes to `attributes`.
META = {
    "CITATIONS": "citations",
    "CITATION": "citations",
    "TECTONIC SETTING": "tectonic_setting",
    "LOCATION": "location",
    "LOCATION COMMENT": "location_comment",
    "LATITUDE MIN": "latitude_min", "LATITUDE (MIN.)": "latitude_min",
    "LATITUDE MAX": "latitude_max", "LATITUDE (MAX.)": "latitude_max",
    "LONGITUDE MIN": "longitude_min", "LONGITUDE (MIN.)": "longitude_min",
    "LONGITUDE MAX": "longitude_max", "LONGITUDE (MAX.)": "longitude_max",
    "LAND OR SEA": "land_or_sea", "LAND/SEA (SAMPLING)": "land_or_sea",
    "ELEVATION MIN": "elevation_min", "ELEVATION (MIN.)": "elevation_min",
    "ELEVATION MAX": "elevation_max", "ELEVATION (MAX.)": "elevation_max",
    "SAMPLE NAME": "sample_name",
    "ROCK NAME": "rock_name",
    "MIN. AGE (YRS.)": "age_min",
    "MAX. AGE (YRS.)": "age_max",
    "GEOL.": "geological_age_prefix",
    "AGE": "geological_age",
    "ERUPTION DAY": "eruption_day",
    "ERUPTION MONTH": "eruption_month",
    "ERUPTION YEAR": "eruption_year",
    "ROCK TEXTURE": "rock_texture",
    "ROCK TYPE": "rock_type",
    "DRILL DEPTH MIN": "drill_depth_min", "DRILL DEPTH (MIN.)": "drill_depth_min",
    "DRILLING DEPTH (MIN.)": "drill_depth_min",
    # sic: the 2026-09 rock files spell the maximum DRILL DEPTHAX
    "DRILL DEPTHAX": "drill_depth_max", "DRILL DEPTH MAX": "drill_depth_max",
    "DRILL DEPTH (MAX.)": "drill_depth_max", "DRILLING DEPTH (MAX.)": "drill_depth_max",
    "ALTERATION": "alteration",
    "MINERAL": "mineral",
    "MATERIAL": "material",
    "UNIQUE_ID": "unique_id", "UNIQUE ID": "unique_id",
}
FLOAT_META = {"latitude_min", "latitude_max", "longitude_min", "longitude_max",
              "elevation_min", "elevation_max"}
# The major oxides copied into georoc_samples as columns of their own, in wt%.
MAJORS = {
    "SIO2(WT%)": "sio2", "TIO2(WT%)": "tio2", "AL2O3(WT%)": "al2o3", "CR2O3(WT%)": "cr2o3",
    "FE2O3(WT%)": "fe2o3", "FEO(WT%)": "feo", "FEOT(WT%)": "feot", "CAO(WT%)": "cao",
    "MGO(WT%)": "mgo", "MNO(WT%)": "mno", "NIO(WT%)": "nio", "K2O(WT%)": "k2o",
    "NA2O(WT%)": "na2o", "P2O5(WT%)": "p2o5", "H2O(WT%)": "h2o", "H2OT(WT%)": "h2ot",
    "CO2(WT%)": "co2", "LOI(WT%)": "loi",
}


def norm(h):
    return re.sub(r"\s+", " ", h.replace("﻿", "").strip()).upper()


def looks_like_quantity(h):
    """By name, as pygeoroc decides it: a unit in brackets, or a ratio name like SR87_SR86."""
    if not h or h in META:
        return False
    if "(" in h or h.startswith("EPSILON"):
        return True
    return "_" in h and bool(re.search(r"[0-9]", h))


def split_refs(v):
    refs = [int(x) for x in REF.findall(v)]
    return REF.sub("", v).strip(), refs


def to_float(v):
    try:
        x = float(v)
    except ValueError:
        return None
    return x if x == x and abs(x) != float("inf") else None


def quantity_and_unit(h):
    m = UNIT.match(h)
    if m:
        return m.group("q").strip(), m.group("u").strip()
    return h, ""


def records(path, width):
    """Streams the file: ("row", n, fields) for each data row, then ("tail", line) for the rest.

    Text mode with universal newlines turns the bare CRs into line ends; the file is read twice
    (once per pass) rather than held, because the largest files are 700 MB.
    """
    with open(path, encoding="cp1252", errors="replace", newline=None) as fh:
        next(fh, None)                                  # the header
        rowno, in_data = 0, True
        for i, ln in enumerate(fh, start=2):
            s = ln.strip()
            if not in_data:
                yield ("tail", s)
                continue
            if s.startswith("Abbreviations") or s.startswith("References:"):
                in_data = False
                continue
            if not s:
                continue
            fields = next(csv.reader([ln.rstrip("\n")]))
            if len(fields) > width and not any(f.strip() for f in fields[width:]):
                fields = fields[:width]
            if len(fields) != width:
                # A reference after the blank line that ends the minerals' data.
                if REF.match(s.lstrip('"')):
                    in_data = False
                    yield ("tail", s)
                    continue
                raise SystemExit(f"line {i} has {len(fields)} fields, the header {width}")
            rowno += 1
            yield ("row", rowno, fields)


def main():
    path, outdir, compilation, fname = sys.argv[1:5]
    os.makedirs(outdir, exist_ok=True)
    with open(path, encoding="cp1252", errors="replace", newline=None) as fh:
        first = fh.readline()
    if not first.strip():
        raise SystemExit(f"{fname}: empty file")
    keys = [norm(h) for h in next(csv.reader([first.rstrip("\n")]))]
    while keys and keys[-1] == "":
        keys.pop()
    width = len(keys)
    if "SAMPLE NAME" not in keys or not any(k in keys for k in ("CITATIONS", "CITATION")):
        raise SystemExit(f"{fname}: not a GEOROC file; the header starts {keys[:6]}")

    # Pass 1: which bracket-named columns are really numeric.
    candidates = [i for i, k in enumerate(keys) if looks_like_quantity(k)]
    nonempty = dict.fromkeys(candidates, 0)
    numeric = dict.fromkeys(candidates, 0)
    for rec in records(path, width):
        if rec[0] != "row":
            continue
        row = rec[2]
        for i in candidates:
            v = row[i].strip()
            if v:
                nonempty[i] += 1
                if to_float(split_refs(v)[0]) is not None:
                    numeric[i] += 1
    quantity = {i for i in candidates if nonempty[i] == 0 or numeric[i] * 2 >= nonempty[i]}
    unknown = sorted({k for i, k in enumerate(keys) if k and k not in META and i not in quantity})

    # Pass 2: write.
    nrows = nvals = nrefs = 0
    with open(os.path.join(outdir, "samples.jsonl"), "w") as fs, \
         open(os.path.join(outdir, "values.jsonl"), "w") as fv, \
         open(os.path.join(outdir, "references.jsonl"), "w") as fr:
        for rec in records(path, width):
            if rec[0] == "tail":
                m = re.match(r"\[(\d+)\]\s*(.+)", rec[1].strip('"').strip())
                if m:
                    fr.write(json.dumps({"id": int(m.group(1)), "reference": m.group(2).strip()},
                                        ensure_ascii=False) + "\n")
                    nrefs += 1
                continue
            _, rowno, row = rec
            s = {"compilation": compilation, "file": fname, "row": rowno, "attributes": {}}
            for col in set(META.values()):
                s[col] = None if col in FLOAT_META else ""
            s["citations"] = []
            for col in MAJORS.values():
                s[col] = None
            cell_refs = set()
            vals = []
            for i, (k, raw) in enumerate(zip(keys, row)):
                raw = raw.strip()
                if not k or raw == "":
                    continue
                v, refs = split_refs(raw)
                if k in ("CITATIONS", "CITATION"):
                    s["citations"] = sorted(set(refs))
                    if k == "CITATION" and v:
                        s["attributes"][k] = v      # "CONRAD M. E. (1997)"
                    continue
                cell_refs.update(refs)
                if i in quantity:
                    q, u = quantity_and_unit(k)
                    x = to_float(v)
                    vals.append({"item": k, "quantity": q, "unit": u, "value": x,
                                 "value_text": v, "citations": sorted(set(refs))})
                    if k in MAJORS:
                        s[MAJORS[k]] = x
                elif k in META:
                    col = META[k]
                    s[col] = to_float(v) if col in FLOAT_META else v
                else:
                    s["attributes"][k] = v
            if not s["citations"]:
                s["citations"] = sorted(cell_refs)
            for axis in ("latitude", "longitude"):
                lo, hi = s[axis + "_min"], s[axis + "_max"]
                s[axis] = (lo + hi) / 2 if lo is not None and hi is not None else (lo if lo is not None else hi)
            s["value_count"] = len(vals)
            fs.write(json.dumps(s, ensure_ascii=False) + "\n")
            nrows += 1
            for v in vals:
                v.update({"compilation": compilation, "file": fname, "row": rowno,
                          "unique_id": s["unique_id"], "sample_name": s["sample_name"],
                          "material": s["material"], "mineral": s["mineral"],
                          "rock_type": s["rock_type"], "rock_name": s["rock_name"],
                          "tectonic_setting": s["tectonic_setting"],
                          "latitude": s["latitude"], "longitude": s["longitude"]})
                fv.write(json.dumps(v, ensure_ascii=False) + "\n")
                nvals += 1

    print(nrows, nvals, nrefs, ",".join(unknown) or "-")


if __name__ == "__main__":
    main()
