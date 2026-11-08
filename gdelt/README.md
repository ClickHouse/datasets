# GDELT — machine-coded news events from the world press, with tone and location

The Global Database of Events, Language and Tone: machine-coded world news since **1979**. Every
event the project's coders extract from global media — who did what to whom, where, how
conflictual it was, and how the coverage felt about it.

- Source: <https://www.gdeltproject.org> — plain zipped CSV over HTTP with published manifests
- Coverage: events from 1979-01-01; mentions and the 2.0 knowledge graph from 2015-02-18
- Updates: hourly (GDELT itself publishes every 15 minutes)
- License: GDELT is released for free use with attribution; see the project's
  [terms](https://www.gdeltproject.org/about.html#termsofuse)

## Tables

| Table | Description |
|---|---|
| `gdelt_events` | one coded event: actors, CAMEO action, place, Goldstein score, tone. 1979→ |
| `gdelt_mentions` | one article mentioning one event — who covered it, how fast, in what tone. 2015→ |
| `gdelt_gkg` | the 2.0 Global Knowledge Graph: one row per article, with themes, people, places, quotations and 2,300 emotional measures. 2015→ |
| `gdelt_gkg_v1` | the 1.0 knowledge graph, 2013→. Kept separate — see below |
| `gdelt_files` | the load ledger: one row per unit of work |

## Both generations in one events table

GDELT 1.0 ran from 1979 — yearly files to 2005, monthly to 2013, then daily. GDELT 2.0 started on
2015-02-18 and publishes every fifteen minutes. They differ by exactly **three `*_adm2_code` geo
fields** and by `date_added`, which is a day in 1.0 and a timestamp in 2.0. `version` tells them
apart and leads the sort key.

Reading one generation at the other's field offsets would shift every geo column by one and put
latitudes into country codes — silently, since they are all strings upstream. The loader uses
separate offsets per generation and the monitor checks the result: no impossible coordinates,
country codes that look like country codes, and `adm2` empty for every 1.0 row.

1.0 is still published alongside 2.0, so the loader takes **1.0 up to the day 2.0 begins and 2.0
after**. Loading both would double every event after 2015-02-18 under two version labels.
`GDELT_V1_CUTOFF` moves that seam if you want the overlap.

One more wrinkle: 1.0 files are **57 columns before 2013-04 and 58 after** — `SOURCEURL` was added
partway through, and the yearly and monthly bulk files predate it. The loader declares 58 and lets
short rows pad, so `source_url` is empty for the old files, which is what it honestly is.

## The 1.0 knowledge graph keeps its own table

`gdelt_gkg_v1` is eleven coarse columns against 2.0's twenty-seven: no character offsets, no GCAM,
no quotations, no images, and `THEMES` and `TONE` encoded differently. Mapping it onto the 2.0
schema would mean inventing twenty empty columns and quietly changing the meaning of the three
that do line up. It is worth having for the two years before 2.0 existed.

## GKG columns are kept packed

Most GKG columns are GDELT's own encodings — a theme list is `THEME,offset;THEME,offset;…`, GCAM
is `wc:123,c1.1:4,v11.1:0.3,…`. They are stored verbatim. Parsing them into arrays would mean
choosing one of several reasonable splits and baking it in; `splitByChar` at query time costs
little and keeps the original addressable. `queries/06_gkg_themes.sql` shows the idiom.

## Loading

```
lib/run.sh gdelt populate --local
```

1.22 million files, ~3.2 TB compressed — a job of weeks, so `gdelt_files` records every unit and a
rerun skips it.

| kind | files | compressed |
|---|---:|---:|
| gkg | 401,197 | **2.88 TB** |
| mentions | 401,192 | 70 GB |
| events | 406,228 | 94 GB |
| gkg_v1 | 9,844 | 190 GB |

Kinds are ordered smallest first on purpose: events and mentions together are 110 GB and answer
most of what GDELT is used for, while the knowledge graph is twenty-five times that and can grind
afterwards without holding them up.

A unit is a day for 2.0 (96 fifteen-minute files) and a single file for 1.0, because 1.0 is not
daily throughout — forcing it into days would have missed the first 34 years entirely.
