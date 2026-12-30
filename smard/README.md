# SMARD — the German electricity market, by control area

Generation by technology, consumption, forecasts, cross-border flows and balancing energy for Germany,
Austria and Luxembourg every 15 minutes since 2015 — and, unlike most European electricity data, for each
of the grid operators' control areas separately: **50Hertz, Amprion, TenneT and TransnetBW**, plus APG in
Austria and Creos in Luxembourg.

- Source: [smard.de](https://www.smard.de/en), by Bundesnetzagentur, the German federal network regulator
- Coverage: 2015 to today; the day-ahead forecasts reach tomorrow
- Updates: hourly
- License: [CC BY 4.0](https://www.smard.de/en/datennutzung), attribution `Bundesnetzagentur | SMARD.de`

## Tables

| Table | Description |
|---|---|
| `smard` | one quarter-hour of one series in one region, in MWh |
| `smard_capacity` | installed capacity per technology and region, by year, in MW |
| `smard_costs` | what balancing, redispatch and countertrading cost the operators, by month, in EUR |
| `smard_series` | every series: its unit, original title and the regions that have it |
| `smard_loaded` | the load ledger: how many values the source returned for each period |

```sql
-- The last day in the 50Hertz zone: wind against consumption, in average megawatts.
SELECT toStartOfHour(time) AS hour,
       round(4 * avgIf(value, series = 'wind_onshore')) AS wind_mw,
       round(4 * avgIf(value, series = 'grid_load')) AS load_mw
FROM datasets.smard FINAL
WHERE region = '50Hertz' AND category IN ('actual_generation', 'actual_consumption')
  AND time >= now() - INTERVAL 1 DAY AND time < now()
GROUP BY hour ORDER BY hour;
```

More in [`queries/`](queries/): the generation mix of each control area, forecast errors, physical flows by
neighbour, the cost of redispatch and capacity factors.

## Megawatt-hours, not megawatts

A value is the energy of one quarter of an hour. Sum it to get energy; multiply it by four to get the average
power. The exception is `price` in the category `balancing_energy`, which is in EUR/MWh.

## The regions overlap

50Hertz is a part of `DE`, which is a part of `DE-LU`. `scope` says which level a region is: `control_area`,
`country` or `bidding_zone`. Never sum over more than one of them. `DE-AT-LU` was the bidding zone until
October 2018, and `DE-LU` has been since.

## How current it is

It depends on the operator. 50Hertz and TransnetBW are usually less than an hour behind. TenneT's wind and
solar, and Amprion's solar, can be days behind (2.5 and 1.5 days on 2026-12-30), and so is anything
that is computed from them. A sum over the four areas for the last few days is therefore incomplete.

Times are in UTC. The source's days and years are German ones: use `toYear(time, 'Europe/Berlin')`.

## Flows

In `scheduled_commercial_exchanges` and `cross_border_physical_flows` the `series` is `export`, `import` or
`net_export`, and `partner` is the other side. **Imports are negative**, so the borders of a region sum to
its net export.

## Revisions

The grid operators correct their numbers, sometimes years later. A corrected value is a new row under the same
key, with a later `updated_at`, so read with `FINAL`. The hourly update compares the last week with the source,
the daily one compares the current and the previous quarter, and all of history is compared about once a month.

Only the values that changed are inserted. A value the source withdraws without a replacement stays in
the table.

An interval the source shows as `-` has no row. A zero is a zero and is kept.

## What is not here

**Day-ahead prices.** SMARD shows them, but its terms of use say that the licensing of wholesale prices is
under examination, so they are left out. [`energy_charts`](../energy_charts/) has the zones whose prices are
marked CC BY 4.0.

50Hertz publishes more on its own website, such as individual redispatch measures and the vertical grid load, but
does not permit automated downloads without written consent.

## See also

- [`energy_charts`](../energy_charts/) — generation, load and flows for the rest of Europe, by country, and the
  grid frequency
- [`opsd`](../opsd/) — hourly data for 32 countries, with the German control areas, until 2020
- [`neso`](../neso/), [`eia930`](../eia930/), [`aemo_nem`](../aemo_nem/) — Great Britain, the United States and
  Australia

## Loading

```
smard/populate/run.sh      # about 4,000 requests, an hour and a half
```

Safe to interrupt and to repeat. The unit of work is a quarter of a year of one region, because SMARD's download
form gives up on anything it cannot produce in a minute. The names of the series are in
[`series.tsv`](series.tsv), made by [`tools/series.py`](tools/series.py); the monitor reports a series
that the source has and the file lacks.
