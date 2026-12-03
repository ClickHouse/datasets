#!/usr/bin/env python3
"""Turn one Energy-Charts v1 response into TSV for ClickHouse.

The v1 endpoints return parallel arrays - a vector of unix seconds and, beside it, one vector per
series identified by its human-readable name. v2 returns the same numbers as a list of objects
carrying stable ids, units and a license, and serialises them thirty times more slowly: measured
2026-10-17, a year of German public power is 5.4 MB in 2.9 s from v1 and 21 MB in 93 s from v2.

So the loader takes the metadata from v2 once per country and the data from v1 every time, and
this script is the join between them. The map is a TSV of `name<TAB>id<TAB>unit` written from
energy_charts_series; a name that is not in it is a FAILURE, not a skipped column. That is the
whole point of having the map: a new production type appearing in a country's mix must stop the
load and be looked at, not vanish into a filter.

Nulls are dropped rather than stored. A country that does not report geothermal sends null for it
in every interval, and a row of null in every interval is not a fact worth keeping fifteen million
times. Absence means "not reported", which is what the source means.

  convert.py public_power    <json> <map.tsv> <country> <scope> [year]  -> country scope time series unit value
  convert.py price           <json> <map.tsv> <zone>           [year]  -> zone time price
  convert.py cbet|cbpf       <json> <map.tsv> <country> <kind>  [year]  -> kind country neighbour time value
  convert.py installed_power <json> <map.tsv> <country> <step>         -> country step period series unit value
  convert.py frequency       <json> <map.tsv>                          -> time hz

A trailing `year` keeps only the rows inside that UTC year, and `--after <unix seconds>` drops
rows at or before a timestamp already in the table - which is how the current year is topped up
daily without re-inserting everything that is already there. A unit of work is one (key, year) and
has to stay inside it: the API reads an unqualified `start=2025-01-01` in the country's own
timezone, which puts the first eighty-four quarter-hours of a German year into 2024 UTC, where
they would be loaded again as part of 2024 and counted twice.

Prints the number of points seen (before nulls were dropped) to stderr as `points=<n>`.
"""
import json, re
import sys
from datetime import datetime, timezone

# The cross-border endpoints name the country on the other side of the border in English, and the
# v2 id is a slug of that name rather than a country code - so `neighbour` would not join to
# `country` without this. The codes are the API's own, which are ISO-3166 alpha-2 with two
# exceptions it makes and this follows: `uk` rather than `gb` for the United Kingdom, and `xk` for
# Kosovo, which has no ISO code. Northern Ireland has neither a code nor a country entry; it
# appears here because SONI balances it separately from the rest of Great Britain, and it is given
# `uk-ni` so that it is visibly not an ISO code.
#
# Slugs seen in the responses were collected by asking every country for its borders on
# 2026-10-17; the rest of Europe and the Mediterranean are listed too, so that a new interconnector
# does not stop the load for no reason. One that is still unknown DOES stop it: a border partner
# this cannot name is a border partner nobody would notice was missing.
NEIGHBOUR_CODE = {
    "albania": "al", "algeria": "dz", "andorra": "ad", "armenia": "am", "austria": "at",
    "azerbaijan": "az", "belarus": "by", "belgium": "be", "bosnia_herzegovina": "ba",
    "bulgaria": "bg", "croatia": "hr", "cyprus": "cy", "czech_republic": "cz", "denmark": "dk",
    "egypt": "eg", "estonia": "ee", "finland": "fi", "france": "fr", "georgia": "ge",
    "germany": "de", "great_britain": "uk", "greece": "gr", "hungary": "hu", "iceland": "is",
    "ireland": "ie", "israel": "il", "italy": "it", "jordan": "jo", "kosovo": "xk",
    "latvia": "lv", "lebanon": "lb", "libya": "ly", "liechtenstein": "li", "lithuania": "lt",
    "luxembourg": "lu", "malta": "mt", "moldova": "md", "monaco": "mc", "montenegro": "me",
    "morocco": "ma", "netherlands": "nl", "north_macedonia": "mk", "northern_ireland": "uk-ni",
    "norway": "no", "poland": "pl", "portugal": "pt", "romania": "ro", "russia": "ru",
    "san_marino": "sm", "serbia": "rs", "slovakia": "sk", "slovenia": "si", "spain": "es",
    "sweden": "se", "switzerland": "ch", "syria": "sy", "tunisia": "tn", "turkey": "tr",
    "ukraine": "ua", "united_kingdom": "uk",
}


def die(msg):
    sys.stderr.write("convert.py: %s\n" % msg)
    sys.exit(1)


def load_map(path):
    """name -> (id, unit), from energy_charts_series."""
    m = {}
    with open(path) as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3:
                continue
            m[parts[0]] = (parts[1], parts[2])
    return m


YEAR = None
AFTER = None   # unix seconds; rows at or before this are already in the table


def ts(unix_seconds):
    """Formatted UTC timestamp, or None if the row is outside this unit's year or already loaded."""
    if AFTER is not None and unix_seconds <= AFTER:
        return None
    t = datetime.fromtimestamp(unix_seconds, timezone.utc)
    if YEAR is not None and t.year != YEAR:
        return None
    return t.strftime("%Y-%m-%d %H:%M:%S")


def esc(s):
    return s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n")


def series_rows(doc, key, name_map, emit):
    """Walk a v1 {unix_seconds: [...], <key>: [{name, data}, ...]} document."""
    times = doc.get("unix_seconds") or doc.get("time")
    if not times:
        return 0
    points = 0
    for s in doc.get(key) or []:
        name = s.get("name")
        data = s.get("data") or []
        if name not in name_map:
            die("series %r is not in the series map; the source added something, "
                "and guessing what it is would be worse than stopping" % name)
        sid, unit = name_map[name]
        if len(data) != len(times):
            die("series %r has %d values against %d timestamps" % (name, len(data), len(times)))
        for t, v in zip(times, data):
            points += 1
            if v is None:
                continue
            emit(t, sid, unit, v)
    return points


def arg(i, default=None):
    return sys.argv[i] if len(sys.argv) > i and sys.argv[i] != "" else default


def main():
    global YEAR, AFTER
    for i, a in enumerate(sys.argv):
        if a == "--after" and i + 1 < len(sys.argv):
            AFTER = int(sys.argv[i + 1])
    endpoint = sys.argv[1]
    doc = json.load(open(sys.argv[2]))
    out = sys.stdout
    points = 0

    if endpoint == "frequency":
        times = doc.get("unix_seconds") or []
        data = doc.get("data") or []
        if len(times) != len(data):
            die("%d timestamps against %d values" % (len(times), len(data)))
        for t, v in zip(times, data):
            points += 1
            if v is None:
                continue
            at = ts(t)
            if at:
                out.write("%s\t%s\n" % (at, v))

    elif endpoint == "price":
        zone = sys.argv[4]
        YEAR = int(arg(5)) if arg(5) else None
        times = doc.get("unix_seconds") or []
        data = doc.get("price") or []
        if len(times) != len(data):
            die("%d timestamps against %d prices" % (len(times), len(data)))
        for t, v in zip(times, data):
            points += 1
            if v is None:
                continue
            at = ts(t)
            if at:
                out.write("%s\t%s\t%s\n" % (esc(zone), at, v))

    elif endpoint == "public_power":
        country, scope = sys.argv[4], sys.argv[5]
        YEAR = int(arg(6)) if arg(6) else None
        name_map = load_map(sys.argv[3])

        def emit(t, sid, unit, v):
            at = ts(t)
            if at:
                out.write("%s\t%s\t%s\t%s\t%s\t%s\n"
                          % (esc(country), scope, at, sid, unit, v))
        points = series_rows(doc, "production_types", name_map, emit)

    elif endpoint in ("cbet", "cbpf"):
        country, kind = sys.argv[4], sys.argv[5]
        YEAR = int(arg(6)) if arg(6) else None
        name_map = load_map(sys.argv[3])
        # The source's own 'sum' series is the net over all borders; it is stored with an empty
        # neighbour so that it is filterable rather than silently double-counted.
        def emit(t, sid, unit, v):
            if sid == "sum":
                code = ""
            elif sid in NEIGHBOUR_CODE:
                code = NEIGHBOUR_CODE[sid]
            else:
                die("no country code for border partner %r; add it to NEIGHBOUR_CODE" % sid)
            at = ts(t)
            if at:
                out.write("%s\t%s\t%s\t%s\t%s\n" % (kind, esc(country), code, at, v))
        points = series_rows(doc, "countries", name_map, emit)

    elif endpoint == "installed_power":
        country, step = sys.argv[4], sys.argv[5]
        name_map = load_map(sys.argv[3])
        labels = doc.get("time") or []
        for s in doc.get("production_types") or []:
            name, data = s.get("name"), s.get("data") or []
            if name not in name_map:
                die("series %r is not in the series map" % name)
            sid, unit = name_map[name]
            if len(data) != len(labels):
                die("series %r has %d values against %d periods" % (name, len(data), len(labels)))
            for label, v in zip(labels, data):
                points += 1
                if v is None:
                    continue
                # The monthly label is 'MM.YYYY', not ISO. The API sends '2024' for a yearly
                # step and '01.2002' - German order, dot separated - for a monthly one. Appending
                # '-01' to that produced '01.2002-01', which ClickHouse rejected outright; the
                # value of this being a hard parse rather than a concatenation is that a third
                # format shows up as a failed load rather than as a silently wrong date.
                #
                # The value is the state at the END of the period; `period` is its first day so
                # that it sorts and joins.
                label = str(label)
                if re.fullmatch(r"\d{4}", label):
                    period = label + "-01-01"
                elif re.fullmatch(r"\d{2}\.\d{4}", label):
                    mm, yyyy = label.split(".")
                    period = "%s-%s-01" % (yyyy, mm)
                elif re.fullmatch(r"\d{4}-\d{2}", label):
                    period = label + "-01"
                else:
                    die("unrecognised period label %r for %s/%s" % (label, country, step))
                out.write("%s\t%s\t%s\t%s\t%s\t%s\n"
                          % (esc(country), step, period, sid, unit, v))
    else:
        die("unknown endpoint %r" % endpoint)

    sys.stderr.write("points=%d\n" % points)


if __name__ == "__main__":
    main()
