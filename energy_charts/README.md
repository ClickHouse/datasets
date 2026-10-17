# Energy-Charts — European electricity, and the continent's heartbeat

Generation by production type, load, day-ahead prices, cross-border flows and installed capacity
for 39 European countries at 15-minute resolution — plus the mains frequency of continental
Europe, once a second, since May 2022.

- Source: [api.energy-charts.info](https://api.energy-charts.info/), by Fraunhofer ISE
- Coverage: 2015 to yesterday; frequency from 2022-05-01
- Updates: daily
- License: CC BY 4.0, attribution `energy-charts.info` — **except day-ahead prices**, see below

## Tables

| Table | Rows | Description |
|---|---|---|
| `energy_charts` | ~100 million | one interval of one country's one production type, in MW |
| `energy_charts_price` | ~5 million | day-ahead spot price per bidding zone, EUR/MWh |
| `energy_charts_cross_border` | ~40 million | power across a border, scheduled and physical, in GW |
| `energy_charts_installed` | ~20 thousand | installed capacity per country and technology, by year and month |
| `energy_charts_frequency` | ~140 million | the grid frequency of RG Continental Europe, once a second |
| `energy_charts_series` | ~900 | what every series id means, taken from the source |
| `energy_charts_loaded` | ~2,500 | the load ledger: one row per request |

## Why this one

ENTSO-E's transparency platform is the authoritative source for European electricity and it wants
an API token, has a request quota, and publishes in a shape that takes a week to learn. Fraunhofer
ISE has spent since 2011 collecting, harmonising and republishing the same numbers at
energy-charts.info, and the REST API behind it needs **no key and no registration**.

For the years it covers it is also the live successor to
[`opsd`](../opsd/) — Open Power System Data, the standard European research dataset, which stopped
in September 2020 when its funding ended. Where `opsd` is an archive, this is a feed.

```sql
-- The duck curve, German edition: what solar does to residual load on a June day.
SELECT toStartOfHour(time) AS hour,
       round(sumIf(value, series = 'load') / 1000, 1) AS load_gw,
       round(sumIf(value, series = 'solar') / 1000, 1) AS solar_gw,
       round(sumIf(value, series = 'residual_load') / 1000, 1) AS residual_gw
FROM datasets.energy_charts
WHERE country = 'de' AND time >= '2025-06-21' AND time < '2025-06-22'
GROUP BY hour ORDER BY hour;
```

More in [`queries/`](queries/): the merit order measured by bucketing hours on how much wind and
sun was blowing, loop flows as the gap between what was traded and what the wires carried, capacity
factors per technology, and the quarter-hourly sawtooth in the grid frequency.

## Prices: most bidding zones are not here, and that is a licence

Every price response carries a `license` field. For the zones Bundesnetzagentur republishes through
SMARD it reads CC BY 4.0. For the rest it reads:

> The data provided herein is for private and internal use only. The utilization of any data,
> whether in its raw or derived form, for external or commercial purposes is expressly prohibited.

That is EPEX SPOT's terms coming through, and it rules those zones out of a dataset this
collection publishes. The loader reads the field on every request rather than carrying a list, so
a zone that changes licence in either direction is followed rather than guessed at, and the monitor
asserts that nothing restricted is in the table and that the restricted zones really were skipped.

Everything else — generation, load, cross-border flows, installed capacity, frequency — is CC BY
4.0 with attribution to energy-charts.info.

## Two APIs, and the cheap one is the one to use

v2 is self-describing: stable series ids, per-series units, the licence, `available_from`. v1
returns parallel arrays and nothing else. v2 is also **thirty times more expensive to serve** —
measured 2026-10-17, one year of German public power is 5.4 MB in 2.9 s from v1 and 21 MB in 93 s
from v2.

So the metadata comes from v2 once per country and lands in `energy_charts_series`; the bulk comes
from v1 and is read through that mapping. A v1 series name with no entry in the mapping **fails the
load** rather than being dropped — a new production type appearing in a country's mix is something
to look at, not something to filter away.

This also makes the vocabulary checkable rather than buried in the loader:

```sql
SELECT series, name, unit FROM datasets.energy_charts_series
WHERE endpoint = 'public_power' AND country = 'fr' ORDER BY series;
```

## `eu` and `all` are not countries

The API's country list contains two aggregates — `eu` and `all` — sitting among the countries they
are made of. A `GROUP BY country` without a filter counts the same megawatt twice. `scope` is
`country` or `aggregate`, and it is the first column of the sort key; the same trap, and the same
fix, as [`eia930`](../eia930/).

The cross-border table has its own version: the source's `sum` series, the net over all of a
country's borders at once, is stored with an empty `neighbour`. Filter it out before summing.

## A year is a UTC year

The API reads `start=2025-01-01` in the **country's own timezone**, so a German year begins at
23:00 UTC on 31 December and a year's response spills eighty-four quarter-hours into the previous
one. The time-series tables partition by (country, year) because that is exactly the loader's unit
of work — one request, one atomic `REPLACE PARTITION`, no mutations, which `plain_rewritable` does
not support anyway — so that spill would have made loading 2025 replace the 2024 partition with
eighty-four rows.

Requests are therefore made in ISO 8601 with a `Z`, the converter filters to the year as well, and
the loader refuses to swap if a single unit ever produces more than one partition.

## Absence, not zero

A country that does not report geothermal has **no geothermal rows**, rather than rows of zero.
The source sends null and the null is dropped. Geothermal output of zero and no geothermal plants
are different facts, and they become the same fact the moment you store the second as the first.

## Installed capacity is labelled by period end, and runs to 2030

Every other table here labels an interval by its start. `energy_charts_installed` does not, because
the source does not: the value against 2024 is the capacity standing at the *end* of 2024. `period`
is the first day of the labelled year or month so that it sorts and joins.

Several German series reach 2030 — `wind_onshore_planned_eeg_2023`, `solar_planned_eeg_2023`,
`wind_offshore_planned_windseeg`. Those are statutory expansion targets, not measurements. They are
kept because the gap between a target and the build-out beside it is the interesting part, and the
monitor asserts that nothing dated in the future is missing `planned` from its name.

## Politeness

The API rate-limits, and tightly: a loop of 39 requests two seconds apart got 27 of them back as
429, and six seconds apart still lost five. The loader makes **one request at a time with an
eight-second pause** and backs off to a minute when it is told to.

Do not raise `EC_JOBS` or lower `EC_PAUSE`. This is a research institute's free service with no key
and no quota to buy, nothing here is urgent, and the whole backfill is a few thousand requests
either way.

## Loading

```
energy_charts/populate/run.sh                  # ~2,500 requests, the better part of a day
EC_ONLY=frequency energy_charts/populate/run.sh # ~1,600 more, 140 M rows of one-second samples
```

Safe to interrupt: a (endpoint, country, year) goes into the ledger when it is done and the next
run starts where the last one stopped. The current year is refetched daily, because ENTSO-E
revises and a loader that only appends would keep the first version forever.
