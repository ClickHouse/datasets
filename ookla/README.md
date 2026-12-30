# Ookla Speedtest open data — every result since 2019, aggregated into map tiles

Every Speedtest result since 2019, aggregated into ~610 m map tiles and published quarterly: how
fast the internet actually is, almost everywhere, over seven years.

- Source: `s3://ookla-open-data` (public, anonymous), <https://github.com/teamookla/ookla-open-data>
- Coverage: 2019Q1 to the most recent published quarter, fixed broadband and mobile
- Updates: quarterly, a few weeks after each quarter closes
- License: **CC BY-NC-SA 4.0** — attribution, non-commercial, share-alike. See below.

## Tables

| Table | Description |
|---|---|
| `ookla_performance` | one tile, one quarter, one access type: mean download, upload and latency |
| `ookla_files` | the load ledger, one row per published file |

## The license is the thing to know

This is the only dataset in the collection published under a **non-commercial** license. Ookla
releases it as CC BY-NC-SA 4.0: you may use and redistribute it with attribution, you must share
derivatives under the same terms, and you may not use it commercially. That restriction travels
with the data, and it does not become void by being queryable here.

Attribution Ookla asks for: *"Based on analysis by Ookla® of Speedtest Intelligence® data for
[time period]. Provided by Ookla and accessed [date]. Ookla trademarks used under license and
reprinted with permission."*

## A row is a tile, not a test

Ookla aggregates before publishing. There are no individual results, no client identifiers, no ISP
names and no coordinates finer than a zoom-16 tile. What a row says is: in this square, in this
quarter, over this access type, `tests` tests from `devices` devices averaged these speeds.

That makes `tests` the weight of every average in the row, and ignoring it is the easiest way to
get a wrong answer out of this data — most tiles have a handful of tests, so an unweighted mean
over tiles is a mean over sample sizes of one.

```sql
-- Unweighted, and wrong: every tile counts the same whether it saw 1 test or 40,000.
SELECT round(avg(avg_d_kbps) / 1000, 1) FROM datasets.ookla_performance
WHERE type = 'fixed' AND quarter_start = '2026-04-01';

-- Weighted by tests, which is what "the average speed" means.
SELECT round(sum(avg_d_kbps * tests) / sum(tests) / 1000, 1) FROM datasets.ookla_performance
WHERE type = 'fixed' AND quarter_start = '2026-04-01';
```

It is also a sample of *who runs Speedtest*, which is not a sample of the population: people
measure when they suspect something is wrong, and the tool is far more used in some countries than
others. Comparing a place to itself over time is sound; ranking countries against each other is
reading a selection effect.

## Tiles and quadkeys

`quadkey` is a Bing Maps zoom-16 tile key: sixteen characters, each `0`–`3`, each one naming a
quadrant of the previous level. It is a z-order curve, so a prefix is a square region of the
planet and a prefix match is a range scan on the sort key:

```sql
SELECT count() FROM datasets.ookla_performance WHERE type = 'mobile' AND quadkey LIKE '0313%';
```

`tile` is the same tile as a WKT polygon, and `tile_x`/`tile_y` its centroid. The 2019 and 2020
files do not carry the centroid columns, so the loader computes them from the polygon everywhere —
verified to match the published values exactly on all 6,364,159 rows of 2025Q1, so the column is
uniform across the whole history rather than null for the first two years.

## Schema changes the loader absorbs

`avg_lat_down_ms` and `avg_lat_up_ms` — latency measured *under load*, which is what people
actually feel as lag — were only published from **2022Q3**. They are `NULL` before that, not `0`:
the value was never measured, and a measured zero would be a different claim. `avg_lat_ms` is idle
latency and runs the whole way back.

Because the file schema differs by quarter, a unit of work is one file with its structure declared
explicitly. A glob across all of them would infer from whichever file the listing returned first.

## Seven years on a map

![the world's fixed download speed, year by year](images/speed.png)

The download speed of fixed broadband, one frame a year from 2019 to the year ending in 2026 Q3. Slow is red
and fast is green, on a logarithmic scale. Russia goes dark at the end, because it blocked Speedtest in July
2025. [Query 08](queries/08_speed_over_time_on_a_map.sql) draws the animation, with a frame for every quarter.

Based on analysis by Ookla® of Speedtest Intelligence® data for 2019 Q1 to 2026 Q3. Provided by Ookla and
accessed 2026-12-24. Ookla trademarks used under license and reprinted with permission. The picture is
CC BY-NC-SA 4.0, as the data is.

## Example queries

See [`queries/`](queries/).
