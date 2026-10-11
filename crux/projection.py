#!/usr/bin/env python3
"""Builds the SELECT that maps one CrUX monthly BigQuery table onto datasets.crux_origins.

CrUX has changed shape repeatedly over eight years, so the projection is generated per month from
that month's actual column list rather than hardcoded. A metric the month does not have becomes an
empty array (or zero), which is what the target table stores for "this did not exist yet".

  projection.py <YYYYMM> <file holding DESCRIBE ... FORMAT TSV for that month>

The describe output is needed in full, not just the column names: `experimental` is a struct whose
members also come and go, and its presence says nothing about what is inside it. In 201904 it holds
none of the four members used here; `popularity` appears in 202102, `interaction_to_next_paint`
only exists inside it between 202202 and 202304, and it is gone again once INP becomes a top-level
column. Testing the outer name alone produces "Tuple doesn't have element with name ...".
"""
import sys

month = sys.argv[1]
types = {}
for line in open(sys.argv[2]):
    f = line.rstrip("\n").split("\t")
    if len(f) >= 2:
        types[f[0]] = f[1]
cols = set(types)

def has(column, member):
    """Is `member` a field of this month's `column` struct?"""
    return column in types and member in types[column]

def nn(e):
    return f"assumeNotNull({e})"

def bins(path):
    """The bin array of a histogram at `path`, or [] when that path does not exist this month."""
    return f"{nn(path)}.histogram.bin"

# A Nested column declared through ATTACH TABLE stays one Array(Tuple(...)) rather than being
# flattened into three parallel arrays the way CREATE TABLE would do it. The repository uses ATTACH
# everywhere to pin table UUIDs, so each histogram is a single column here and the projection has
# to produce one, not three - otherwise the insert fails with "Number of columns doesn't match".
HIST_T = "Array(Tuple(start Float64, `end` Float64, density Float32))"

def hist(name, path, present):
    """One Array(Tuple(start, end, density)) column for a histogram metric."""
    if not present:
        return [f"    []::{HIST_T} AS {name}"]
    # CLS bins are Decimal(38,9) upstream and every other metric's are Int64; toFloat64 takes both.
    return [f"    arrayMap(x -> (toFloat64(x.1), toFloat64(x.2), toFloat32(x.3)), {bins(path)})::{HIST_T} AS {name}"]

exp = "experimental" in cols            # the grab-bag of not-yet-promoted metrics, from 201904
out = ["SELECT",
       f"    toDate('{month[:4]}-{month[4:]}-01') AS month",
       "    origin"]

out.append("    " + (f"{nn('form_factor')}.name" if "form_factor" in cols else "''") + " AS form_factor")
# Dropped in 202506 along with first_input; empty string rather than null keeps it in the sort key.
out.append("    " + (f"{nn('effective_connection_type')}.name" if "effective_connection_type" in cols else "''")
           + " AS effective_connection_type")
# popularity.rank is the top-N bucket, published from 202102.
out.append("    " + (f"{nn(nn('experimental') + '.popularity')}.rank"
                     if has("experimental", "popularity") else "NULL::Nullable(UInt32)") + " AS rank")

out += hist("first_paint", "first_paint", "first_paint" in cols)
out += hist("first_contentful_paint", "first_contentful_paint", "first_contentful_paint" in cols)
out += hist("largest_contentful_paint", "largest_contentful_paint", "largest_contentful_paint" in cols)
out += hist("dom_content_loaded", "dom_content_loaded", "dom_content_loaded" in cols)
out += hist("onload", "onload", "onload" in cols)
# Three metrics changed home over the eight years, so each is a fallback chain rather than one
# path. Where two homes overlap the later one wins, because that is the one CrUX kept.
# CLS: experimental.cumulative_layout_shift (201905-202110) -> layout_instability (201911-).
if has("layout_instability", "cumulative_layout_shift"):
    out += hist("cumulative_layout_shift", nn("layout_instability") + ".cumulative_layout_shift", True)
elif has("experimental", "cumulative_layout_shift"):
    out += hist("cumulative_layout_shift", nn("experimental") + ".cumulative_layout_shift", True)
else:
    out += hist("cumulative_layout_shift", "", False)
# Published for six months in 2021 only, while CrUX was settling on the capped definition.
out += hist("uncapped_cumulative_layout_shift", nn("experimental") + ".uncapped_cumulative_layout_shift",
            has("experimental", "uncapped_cumulative_layout_shift"))
# FID: experimental.first_input_delay (201806-201910) -> first_input.delay (201911-202408).
if has("first_input", "delay"):
    out += hist("first_input_delay", nn("first_input") + ".delay", True)
elif has("experimental", "first_input_delay"):
    out += hist("first_input_delay", nn("experimental") + ".first_input_delay", True)
else:
    out += hist("first_input_delay", "", False)
# INP was published under experimental first and promoted to a top-level column in 202305. Prefer
# the top-level one; fall back to experimental so the 202303-202304 months are not empty.
if "interaction_to_next_paint" in cols:
    out += hist("interaction_to_next_paint", "interaction_to_next_paint", True)
elif has("experimental", "interaction_to_next_paint"):
    out += hist("interaction_to_next_paint", nn("experimental") + ".interaction_to_next_paint", True)
elif has("experimental", "responsiveness"):
    # What INP was called for three months in early 2022.
    out += hist("interaction_to_next_paint", nn("experimental") + ".responsiveness", True)
else:
    out += hist("interaction_to_next_paint", "", False)
out += hist("round_trip_time", "round_trip_time", "round_trip_time" in cols)
out += hist("time_to_first_byte", nn("experimental") + ".time_to_first_byte",
            has("experimental", "time_to_first_byte"))

nav = ["navigate", "navigate_cache", "reload", "restore", "back_forward", "back_forward_cache", "prerender"]
for n in nav:
    e = (f"toFloat32({nn('navigation_types')}.{n}.fraction)"
         if has("navigation_types", n) else "0::Float32")
    out.append(f"    {e} AS nav_{n}")

for n in ["accept", "deny", "ignore", "dismiss"]:
    e = (f"toFloat32({nn(nn('experimental') + '.permission')}.notifications.{n})"
         if has("experimental", "permission") else "0::Float32")
    out.append(f"    {e} AS notif_{n}")

out.append("    now() AS retrieved_at")
print(",\n".join(out[:1] + [o for o in out[1:]]).replace("SELECT,", "SELECT", 1))
print(f"FROM bigquery(crux_bq, dataset='all', table='{month}')")
