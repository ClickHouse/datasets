# NESO — Great Britain's grid, half hour by half hour since 2001

National electricity demand, embedded solar and wind, every interconnector flow, the generation
mix and the carbon intensity of British electricity — published by the system operator itself.

- Source: [NESO data portal](https://www.neso.energy/data-portal) — CKAN, no key, no registration
- Coverage: demand from 2001, generation mix and carbon intensity from 2009; half-hourly
- Updates: daily
- License: NESO Open Data Licence. **Attribution required: "Supported by National Energy SO Open
  Data"**

## Tables

| Table | Rows | Description |
|---|---|---|
| `neso_demand` | ~6 million | one settlement period of one series: demand, embedded generation, interconnector flow |
| `neso_generation_mix` | ~5 million | one half hour of one fuel, aggregate or the carbon intensity |
| `neso_loaded` | ~26 | the load ledger: one row per published file |

## Why this and not `energy_charts`

Great Britain is already in [`energy_charts`](../energy_charts/) as country `uk`, with its
transmission-level generation mix. Two things are only here.

**Embedded generation.** Britain has roughly 17 GW of solar and 6 GW of wind connected to
*distribution* networks rather than to the transmission system. The system operator cannot meter
it — it appears as demand that did not happen — so NESO estimates it, and those estimates are
`EMBEDDED_SOLAR_GENERATION` and `EMBEDDED_WIND_GENERATION`. They are the reason British midday
demand now dips on a sunny Sunday, and nothing else in this collection has them.

They are an *estimate*, and it shows at the edges: 105 of the 12,954 half hours at one in the
morning report non-zero embedded solar, the largest of them 11 MW. That is a model, not a panel.

**Depth.** The demand series start in **2001**, eight years before anything else here.

```sql
-- The decline of British electricity demand, and the embedded solar that explains some of it.
SELECT toYear(time) AS year,
       round(avgIf(value, series = 'ND') / 1000, 2) AS metered_gw,
       round(avgIf(value, series = 'EMBEDDED_SOLAR_CAPACITY') / 1000, 2) AS rooftop_solar_gw
FROM datasets.neso_demand
GROUP BY year ORDER BY year;
```

More in [`queries/`](queries/): the death of coal in one table, the British duck curve arriving
between 2012 and 2024, every interconnector in the order it was built, and the two days a year
that break naive timestamps.

## Settlement periods, and the two days that break everything

A **settlement period** is half an hour, numbered from 1, and a **settlement day** is the *local*
day. So the day the clocks go forward has **46** periods and the day they go back has **50** —
and both of those are in the data, every year, exactly once.

That makes `(settlement_date, settlement_period)` the only unambiguous label the source has, and
it is kept. `time` is derived from it as

```
midnight London on settlement_date  +  (settlement_period - 1) × 30 minutes
```

which is exact on every day of the year, because a settlement period is thirty *real* minutes and
the start of a local day is a well-defined instant. Verified on 2024-03-31, where period 2 is
00:30 and period 3 is 02:00, and on 2024-10-27, where periods 4 and 6 are both half past one —
once in BST and once in GMT. Any arithmetic that starts from a wall clock gets one of those two
days wrong, and the monitor asserts the long day really is an hour longer than the short one.

`neso_generation_mix` is different: its timestamps are plain UTC, confirmed by the solar peak
landing at 12:00–13:00 UTC in June, which is solar noon in Britain.

## The current year is a live feed, and it says so

The current year's demand CSV is published as a *forecast* for periods NESO has not settled yet,
with a `FORECAST_ACTUAL_INDICATOR` column the historical files do not have. That column becomes
`is_forecast`, and every row from a historical file is `0` — because it is.

It matters. A loader that ignored the flag would put NESO's own forecasts into a table of
measurements with nothing downstream able to tell them apart. The monitor asserts that no year
before the current one contains a forecast.

NESO settles before it publishes, so the demand data runs a few weeks behind — it reached
2026-09-25 on 2026-10-17. The generation mix is close to live.

## Long, not wide, because Britain keeps plugging in cables

IFA2 and NSL opened in 2021, ElecLink in 2022, Viking in 2023, Greenlink in 2024. Each one is a
new column in the published CSV. A wide table would be a schema change every time, so this is one
row per (time, series).

**Two different absences, and they are not the same.** A column that does not exist in a year's
file produces *no rows* for that year — `NA` is dropped rather than stored, because a flow of zero
would be a claim that a cable existed and carried nothing. But once the column does exist, NESO
backfills every earlier settlement period of that file with a real `0`. So Viking Link has rows
from 2019 and carried nothing until 2023:

| cable | first row | first non-zero flow |
|---|---|---|
| IFA | 2001 | 2001 |
| BritNed | 2009 | 2011 |
| East-West | 2009 | 2012 |
| Nemo | 2009 | 2019 |
| IFA2 | 2009 | 2020 |
| NSL / ElecLink | 2019 | 2021 |
| Viking | 2019 | 2023 |
| Greenlink | 2019 | 2024 |

The right-hand column is the real commissioning history. **Filter on `value != 0` if you want
when a cable started working**, not on `min(time)`.

The loader knows the full list of measurement columns, and a column in the file that is not in the
list **fails the load**. That is the point of the list: the next interconnector should stop the
loader and be looked at, not be silently dropped.

## Three kinds in one column

`neso_generation_mix` mixes three things the source puts in one row, and `kind` keeps them apart:

| `kind` | series | unit |
|---|---|---|
| `fuel` | GAS, COAL, NUCLEAR, WIND, WIND_EMB, HYDRO, IMPORTS, BIOMASS, OTHER, SOLAR, STORAGE | MW |
| `total` | GENERATION, FOSSIL, RENEWABLE, LOW_CARBON, ZERO_CARBON | MW |
| `intensity` | CARBON_INTENSITY | gCO2/kWh |

The totals are sums of the fuels beside them — `GENERATION` is the sum of all eleven, including
`WIND_EMB`, and over 2024 it agrees to the last published decimal. So a `GROUP BY series` without
a filter on `kind` counts the same megawatt three times and then adds a number of grams to it —
the same trap `scope` guards in [`eia930`](../eia930/) and `energy_charts`.

The source also publishes a percentage for every series. Those are **dropped**: they are the
series beside them divided by `GENERATION`, exactly, and a third unit in the same column buys
nothing that a subquery does not.

## Loading

```
neso/populate/run.sh            # ~26 CSVs, about 110 MB, one at a time
```

Fetched serially rather than in parallel: the NESO license reserves their right to throttle a
client that degrades the service, and there is nothing here worth hurrying.
