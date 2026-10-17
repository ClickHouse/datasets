# LODES — every commute in America, 2002 to 2023

Where every job in the United States is worked, where the person holding it lives, and what kind
of job it is — at census block resolution, for twenty-two years.

- Source: [LEHD LODES](https://lehd.ces.census.gov/data/lodes/) version 8, US Census Bureau
- Coverage: 2002–2023, 50 states plus DC and Puerto Rico, 8.2 million census blocks
- Updates: checked weekly; LEHD publishes once a year, about two years in arrears
- License: US Government work, not copyrightable. The Census Bureau asks for attribution

## Tables

| Table | Rows | Description |
|---|---|---|
| `lodes_od` | ~3 billion | jobs between one residence block and one workplace block |
| `lodes_rac` | ~180 million | who lives in a block, counted by job, 41 ways |
| `lodes_wac` | ~180 million | what work happens in a block, 41 ways (plus 10 empty columns — see below) |
| `lodes_xwalk` | 8,180,866 | every census block → county, tract, metro, ZCTA, districts, centroid |
| `lodes_files` | ~4,600 | the load ledger: one row per published file |

## Why this one

The Longitudinal Employer-Household Dynamics program links state unemployment-insurance wage
records to the Census Bureau's business register. That means it does not sample: it sees almost
every job in the country, at both ends, every year. Nothing else public comes close — the ACS
asks about a hundredth of households and the National Household Travel Survey a ten-thousandth.

The price is aggregation and noise infusion: you get counts per census block, not people, and
small cells are perturbed so that nobody can be identified. For anything above a city block that
is invisible, and below one it is the whole point.

```sql
-- Where do the people who work in Manhattan live?
SELECT x.ctyname AS home_county, sum(o.S000) AS jobs
FROM datasets.lodes_od o
INNER JOIN datasets.lodes_xwalk x ON x.tabblk2020 = o.h_geocode
WHERE o.year = 2023 AND intDiv(o.w_geocode, 10000000000) = 36061
GROUP BY home_county ORDER BY jobs DESC LIMIT 20;
```

More in [`queries/`](queries/): commute distance measured rather than surveyed, how self-contained
each county is, the densest employment blocks in the country, and what happened to downtown
employment between 2019 and 2023.

## Every breakdown is a partition, not an addition

This is the thing to know before writing a `SUM`. In `lodes_wac`, the three age groups sum to
`C000`. So do the three earnings bands, the twenty NAICS sectors, the six race categories, the
two ethnicity categories, the two sexes, the five firm-age groups and the five firm-size groups.
Add them all together and you have counted every job *eight times*.

The one exception is education: `CD01`–`CD04` are published only for workers aged 30 and over, so
they sum to `CA02 + CA03` rather than to `C000`. The monitor asserts all of these identities,
because getting one wrong produces a plausible number rather than an error.

`lodes_od` is the same: `SA01+SA02+SA03 = SE01+SE02+SE03 = SI01+SI02+SI03 = S000`.

## Ten columns that are published and empty

`CFA01`–`CFA05` (firm age) and `CFS01`–`CFS05` (firm size) are in the header of every LODES8
workplace file and are **zero in every row**. Checked across California, Texas, New York and
Rhode Island, 2010 through 2023, job types `JT00` and `JT01`: not one non-zero value. LEHD
publishes the columns and does not populate them in version 8.

They are kept, because they are what the source publishes and because LEHD may fill them in
again — and the monitor asserts they are still zero, so that the day that changes the check fails
and this section gets corrected rather than quietly going stale. Until then, a query computing
"share of jobs at firms under two years old" will return `0` or `nan`, not an error.

## `main` and `aux` are complements, not duplicates

The OD files are organised by the state a job is **worked** in. `main` holds the pairs whose
worker also lives in that state; `aux` holds the pairs whose worker lives elsewhere. Neither
contains the other, and the union over all states is every job exactly once — so unlike the
breakdown columns, summing both is correct. Someone commuting from New Jersey to Manhattan
appears in New York's `aux` file and in no other.

## Only `JT00`, and only the totals files

LEHD publishes six job types — `JT00` all jobs, `JT01` primary jobs, `JT02` all private, `JT03`
private primary, `JT04` all federal, `JT05` federal primary — and they are **nested**. `JT00` is
the total; the rest are subsets of it. Loading more than one would put the same job in the table
several times with nothing to tell them apart, so this loads `JT00`.

Likewise the segment files (`ri_wac_SA01_…`, `ri_od_main_SE02_…`) are subsets whose contents are
already *columns* of the `S000`/`C000` file. Only the totals files are read.

## Geocodes are numbers, and their digits mean things

A block code is a 15-digit 2020 census GEOID, stored as a `UInt64` — which drops the leading zero
that Alabama through Connecticut need. That is deliberate: a `UInt64` joins and compresses far
better than a `FixedString(15)`, and the digits are positional, so integer division gets you the
geography without touching the crosswalk:

| want | expression |
|---|---|
| state FIPS | `intDiv(geocode, 1000000000000)` |
| county FIPS | `intDiv(geocode, 10000000000)` |
| tract | `intDiv(geocode, 10000)` |
| block group | `intDiv(geocode, 1000)` |
| printable | `leftPad(toString(geocode), 15, '0')` |

The monitor checks that against the crosswalk's own `cty` and `trct` columns, because every query
that takes the shortcut is wrong together if it ever stops holding.

## Version 8 means 2020 blocks throughout

LEHD restates its entire history on each decennial geography. LODES7 is the same jobs on 2010
blocks; LODES8 is 2002–2023 on 2020 blocks. Loading both would put two incompatible geographies
in one table, so this is LODES8 only and the crosswalk is the 2020 one.

The crosswalk loaded is the **national** file. LEHD publishes one per state and one for the
country; they hold the same rows, so only `us_xwalk` is read and a block appears exactly once.

It covers more than the job files do. Alongside the 52 states and Puerto Rico there are 5,911
blocks of **American Samoa, Guam, the Northern Mariana Islands and the US Virgin Islands** (FIPS
60, 66, 69, 78) with a county code, a centroid and **no state or county name** — LEHD has the
geography but no LODES employment data for them, because no state unemployment-insurance system
covers them. They join to nothing in `lodes_od`, `lodes_rac` or `lodes_wac`.

Two consequences for anything geographic. Latitude runs from **−14.57** (American Samoa) to
**71.4** (Point Barrow). And longitude spans nearly the whole globe — the Aleutians cross the
antimeridian, so Alaska's westernmost block is at −179.11 and its easternmost at **+179.62**. A
bounding box of "the continental US" silently drops two states and four territories.

## What it cannot tell you

A job is counted at the worksite the employer reports, which for a multi-site firm is sometimes
the headquarters. That produces a long tail of implausible commutes — about one job in a hundred
appears to travel more than a thousand kilometres. They are real rows and are kept; the monitor
asserts they stay rare.

It also means **LODES did not see remote work**. A workforce that went home in 2020 did not move
in this data, because the employer still reported the same worksite. What does show is hiring,
closures and relocations, which is why [`queries/06`](queries/06_pandemic.sql) is about the
*change* in jobs per metro rather than about commuting patterns.

## Loading

```
lodes/populate/run.sh       # ~4,600 gzips, 45 GB down, 3 billion rows up — days, not hours
```

Safe to interrupt: the ledger records a file when it is in, and the next run takes the rest.
