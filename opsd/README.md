# Open Power System Data — European electricity, hourly

Load, wind, solar and day-ahead prices for 32 European countries at hourly resolution, cleaned and
harmonised from ENTSO-E's transparency platform. 13.7 million observations over six years.

- Source: [data.open-power-system-data.org](https://data.open-power-system-data.org/time_series/) —
  one CSV, 130 MB, no credentials
- Coverage: **2014-12-31T23:00Z to 2020-09-30T23:00Z**, and no further — see *It stopped in 2020*
- Updates: checked weekly, expecting nothing
- License: OPSD publish the package under CC BY 4.0; the underlying ENTSO-E data is covered by
  ENTSO-E's own terms

## Tables

| Table | Rows | Description |
|---|---|---|
| `opsd` | 13,686,403 | one hour of one series: load, generation, price or capacity |
| `opsd_columns` | 298 | every source column and what this loader decided it meant |

## Why it exists

ENTSO-E's transparency platform is comprehensive, authoritative and a misery to work with:
inconsistent units, overlapping revisions, country-specific quirks and an API that wants a token.
OPSD took it and published a cleaned, gap-filled, harmonised version as a single CSV. For the
years it covers it is *the* European load-and-renewables dataset, and most published European
load-forecasting results are measured against it.

```sql
-- Negative prices: hours when there was so much wind and sun that generators paid to keep running.
SELECT country, zone, toYear(time) AS year, countIf(value < 0) AS negative_hours, round(min(value), 1) AS lowest
FROM datasets.opsd
WHERE variable = 'price_day_ahead'
GROUP BY country, zone, year HAVING negative_hours > 0
ORDER BY negative_hours DESC LIMIT 1000;
```

More in [`queries/`](queries/): the merit order measured by bucketing German hours on how much wind
was blowing and watching the price fall, renewables as a share of load by country, and each TSO's
day-ahead forecast error — the same question [`eia930`](../eia930/) answers for the United States.

## It stopped in 2020

The newest package is **2020-10-06** and the data ends 2020-09-30. OPSD was a funded research
project; the funding ended and nothing has been published since.

This is an archive, not a feed, and the dataset says so rather than pretending. The monitor
deliberately does **not** check freshness — that would page nightly about a project that finished.
The update script still runs weekly, because one HTTP request against a static index page is
cheaper than finding out by accident that it restarted, and because a dataset whose updater was
deleted is a dataset nobody notices has gone stale.

For current European data the live equivalents are ENTSO-E's own platform (free, but it wants an
API token), Fraunhofer's Energy-Charts REST API, and SMARD for Germany — all three verified
reachable without credentials on 2026-10-17, none added yet.

## Long, not wide

The source is 300 columns — `DE_50hertz_wind_onshore_generation_actual` and 297 more — against
50,401 hourly rows. That shape suits a spreadsheet and nothing else: every new country is a schema
change, every query naming a country names a column, and 70% of the cells are empty because not
every country reports every variable in every year.

One row per (hour, country, zone, variable) is the same data with none of that, and ClickHouse
compresses the repeated keys to nothing. Nulls are dropped rather than stored: a row recording that
Cyprus published no offshore wind capacity in 2016 is not a fact worth 15 million repetitions.

**The column names do not parse with a regex.** A column is `<CC>_<rest>`, and `<rest>` is either a
variable or a zone followed by a variable — but the zones are `50hertz`, `amprion`, `tennet`,
`transnetbw` (German TSOs), `NORD`, `CSUD`, `SICI`, `BRNN` and more (Italian bidding zones), `1` to
`5` (Norwegian and Swedish zones), `sem` (the all-Ireland market), `GBN`/`NIR`/`UKM`. Uppercase,
lowercase and numeric, with no rule of shape separating a zone from a variable.

What works is the other direction: the variables are a closed vocabulary of fifteen stems, so
matching the longest stem a column ends with leaves exactly the zone in front of it. All 298
columns decompose that way with nothing left over, and a column matching no stem **fails the load**
rather than vanishing. The decomposition is stored in `opsd_columns` so it can be checked rather
than trusted.

Longest-first matters: `wind_onshore_generation_actual` must be tried before
`wind_generation_actual`, or every onshore column becomes a plain wind column with a zone of
`onshore`.

## Prices are per bidding zone, and wind has a total beside its parts

**`zone = ''` finds no price for any country but Austria.** The day-ahead price is set for a bidding
zone, and OPSD files it there: `DE` / `LU` for Germany with Luxembourg (from 2018-09-30, when that
zone was split from Austria), `GB` / `GBN`, `DK` / `1` and `2`, `IE` / `sem`, and the Italian,
Norwegian and Swedish zones. Load and generation for `DE` / `LU` are there as well, so one zone
answers a question about both.

**`wind_generation_actual` is onshore plus offshore**, reported by some countries beside the two.
Summing `wind%generation_actual` counts that wind twice; sum the two parts instead, which every
country with wind reports.

## Four units in one column

`value` is load and generation in **MW**, `price_day_ahead` in **EUR/MWh**, `*_capacity` in **MW**,
and `*_profile` as a dimensionless **0–1 fraction**. That is the cost of the long shape;
`variable` is what tells them apart, and the monitor asserts each one stays in its own range.

Two things the monitor had to be taught rather than assume. **2.288% of `*_profile` values exceed
1.0**, up to 1.498 — a profile is generation over *registered* capacity, and a capacity register
lags the installations it counts, so a fleet that grew this quarter generates more than last
quarter's denominator says it can. And **exactly one load value of 2,791,562 is impossible**:
Slovakia reports 2,170,811 MW for the hour of 2020-02-01T20:00, against a mean of 3,337 — five
times the entire European grid, for one hour, in one country. It is upstream and it is kept, the
way [`eia930`](../eia930/) keeps PJM's billion-megawatt-hour.

Negative prices are real and are preserved. A surplus of wind with nothing to absorb it drives the
day-ahead price below zero, Germany has had hundreds of such hours, and the monitor asserts they
are still there — a table with none of them would mean they had been clipped.

## Loading

```
opsd/populate/run.sh      # one 130 MB CSV, ~13.7 M rows, a few minutes
```
