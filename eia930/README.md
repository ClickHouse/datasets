# EIA-930 — how the US grid actually ran, hour by hour

Electricity demand, generation split by fuel, trade between neighbours and CO2 emissions, for every
balancing authority in the United States, at hourly resolution since 2015. 78 million hours of the
American grid, from a 665 MB download with no API key.

- Source: [EIA bulk data](https://www.eia.gov/opendata/bulk/) — `EBA.zip`, listed in `manifest.txt`
- Coverage: 2015 to the day before yesterday, 1,537 UTC series
- Updates: daily. EIA refreshes the file each evening US Eastern; it holds everything older than
  seven days
- License: US Government work, not copyrightable. EIA asks for attribution

## Tables

| Table | Rows | Description |
|---|---|---|
| `eia930` | ~78 million | one hour of one series: demand, generation, interchange or CO2 |
| `eia930_series` | 1,537 | the series EIA publishes, with its own description and period |

## Why this one

A balancing authority is the entity that keeps supply and demand matched in real time over some
patch of the grid — CISO for most of California, ERCO for most of Texas, PJM across thirteen
states, down to single-utility islands. Form EIA-930 makes all of them report the same things every
hour: how much electricity was consumed, how much was generated and from what, how much crossed
each border, and what it emitted.

It is the data behind every "renewables hit X% of the grid today" headline, and unlike almost
everything else at this resolution it needs no key, no registration and no scraping. EIA's v2 API
wants a key for per-series requests; the bulk file does not, and it is the whole dataset in one
object that downloads in fifteen seconds.

```sql
-- The US generation mix by year, as the balancing authorities reported it hour by hour.
SELECT toYear(time) AS year,
       round(sumIf(value, fuel = 'COL') / 1e6) AS coal_twh,
       round(sumIf(value, fuel = 'WND') / 1e6) AS wind_twh,
       round(sumIf(value, fuel = 'SUN') / 1e6) AS solar_twh
FROM datasets.eia930
WHERE measure = 'NG' AND fuel != '' AND value IS NOT NULL
GROUP BY year ORDER BY year;
```

More in [`queries/`](queries/): the duck curve measured rather than drawn, each operator's
day-ahead forecast marked against what happened, the grid as a directed trade graph, and carbon
intensity per balancing authority from EIA's own emissions series.

## The series id is the schema

EIA encodes everything in a dotted string, and this table takes it apart so that nobody has to
parse one in a `WHERE` clause:

| series id | `ba` | `measure` | `fuel` | `subregion` | `counterparty` |
|---|---|---|---|---|---|
| `EBA.PJM-ALL.D.H` | PJM | D | | | |
| `EBA.PJM-BC.D.H` | PJM | D | | BC | |
| `EBA.CISO-ALL.NG.SUN.H` | CISO | NG | SUN | | |
| `EBA.TEC-FPC.ID.H` | TEC | ID | | | FPC |
| `EBA.CPLW.CO2.EM.OIL.H` | CPLW | CO2 | OIL | | |

The second field means three different things depending on the measure — a subregion for demand
and generation, a counterparty for interchange, nothing at all for CO2 — which is obvious written
out and invisible in a dotted string. The CO2 series also put their fuel one field later than
everything else, so the loader takes the last field before the frequency suffix rather than a
fixed position.

Measures: `D` demand, `DF` day-ahead demand forecast, `NG` net generation, `TI` total net
interchange, `ID` interchange with one named neighbour, `CO2` emissions.

## UTC only, on purpose

EIA publishes every series twice — suffixed `H` in UTC and `HL` on the balancing authority's local
clock. They are the same measurements: `20261016T06` and `20261015T23-07` are the same hour.

Loading both would double the table with no new information and, worse, make every `count()` and
every `sum()` silently wrong by a factor of two for anyone who did not think to filter. So the
local-time series is skipped, and the monitor asserts that none crept in. Getting local time back
needs each BA's timezone, which EIA publishes separately from this file.

## A gap is not a zero

1.2% of values are `NULL`. That is EIA saying *this balancing authority did not report this hour*,
which is a different fact from an hour of no generation — and they look identical the moment you
store a gap as zero. `value` is `Nullable(Float64)`; aggregate with that in mind.

`Float64` rather than an integer because 2.8% of values are not integral: the megawatthour series
are whole numbers, the CO2 series are not.

## Kept as published, including the impossible

Nine values across four series exceed a hundred million. PJM's Dominion zone reports a demand of
**1,526,640,000 MWh** for the hour of 2021-10-19T03 — about four thousand times the entire United
States, for one hour, in one zone. These are upstream glitches and they are kept, because a
dataset that quietly drops what it finds implausible is a dataset you cannot check. The monitor
asserts they stay a handful; hundreds would mean the parse had started reading the wrong column.

## Loading

```
eia930/populate/run.sh       # 665 MB down, ~78 M rows up
```

There is no backfill: the bulk file is a complete snapshot, every series carrying its whole history
on one line, so the populate and update scripts do the same work and a re-run on the same release
is a no-op. Both tables are replaced whole each time, which is cheaper than working out what
changed in a file that arrives in fifteen seconds.

The timestamps are `YYYYMMDDTHH` with no separators. They are built with `makeDateTime` from fixed
offsets rather than `parseDateTimeBestEffort`, which returns a `DateTime32` and therefore
*saturates* — a corrupt year would arrive as a plausible date in 2106 rather than as an error. That
trap cost this collection a 59-row correction in [`rir_delegations`](../rir_delegations/) and it is
not worth falling into twice.
