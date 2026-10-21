# asos — every hour at every American airfield since 1940

The surface observations aviation runs on: temperature, dew point, wind, pressure, visibility
and rain, decoded from the METAR messages each airfield issues hourly — and more often when
the weather turns. Archived by the Iowa Environmental Mesonet and backfilled to 1940.

- Source: the [Source Cooperative mirror](https://source.coop/dynamical/asos-parquet) of the
  [Iowa Environmental Mesonet ASOS archive](https://mesonet.agron.iastate.edu/ASOS/)
- Coverage: **1940 to today**, 87 year partitions, ~4,100 active stations across 14 countries
- Updates: reload a year; the mirror is refreshed
- License: public domain — US federal observations, redistributed by Iowa State

## Tables

| Table | Rows | Description |
|---|---|---|
| `asos_observations` | loading | one observation: time, station, and what the instruments reported |
| `asos_stations` | ~4,100 | one airfield: where it is, who forecasts for it, how long it has reported |

## NULL is the normal case

A station reports the fields its instruments carry. `gust` is set only when there was a gust,
`p01m` only where the hour is metered, `mslp` only where a barometer is reduced to sea level.
Every measurement is `Nullable`, and **an average over a column is an average over the stations
that report it** — which is not an average over the network. `queries/01` shows how the
coverage of each field changes by decade, and it changes a lot: the ASOS programme of the 1990s
replaced human observers with automated sensors at hundreds of fields at once.

## Every reading is here twice, in two units

METAR is an aviation format, and US aviation is imperial while the science is metric:
`tmpf`/`tmpc`, `dwpf`/`dwpc` and `p01i`/`p01m` are exact conversions of each other. Both are
kept — they are the source's own columns, and a column that is a linear function of its
neighbour compresses to almost nothing.

It also buys the sharpest check this data allows. If a load ever shifted columns along or
mixed two files, `1.8 × C + 32 = F` stops holding, and the monitor asserts it on every row that
has both. The same for `25.4 × inches = mm`.

Where there is no metric twin the units are the aviation ones: **knots** for wind, **inches of
mercury** for the altimeter, **statute miles** for visibility, **millibars** for sea level
pressure.

## Two rows a minute apart are two observations

A field issues a routine METAR each hour and a SPECI whenever conditions change sharply — a
front arriving, visibility collapsing, a thunderstorm starting. So a station with two rows
sixty seconds apart is a station that saw something, not a double insert.

## Loading

```
asos/populate/run.sh                      # all 87 years, a few hours
ASOS_FROM=1990 ASOS_TO=2000 asos/populate/run.sh
```

A year is the unit: one Parquet file each, loaded directly, counted against what arrived, and
skipped if the table already holds that year. An interrupted run resumes at the year it
reached. `asos_stations` is rebuilt at the end from the metadata that rides along on every
observation — there is no separate station download, and a field that moved shows its most
recent position with `first_seen`/`last_seen` giving its span.

## An airfield is not a climate station

The instruments were re-sited, the runways grew, the city came out to meet the airport. The
long records in `queries/05` are the aviation record as it was written, not a homogenised
series. For temperature trends use [`noaa`](../noaa/), which is GHCN-Daily and adjusted for
exactly these breaks; this dataset is better at *weather* — the gust that took the roof off,
the hour the fog closed the field.

## See also

- [`noaa`](../noaa/) — GHCN-Daily, global, homogenised, one row per station-day
- [`noaa_isd`](../noaa_isd/) — the Integrated Surface Database, the same observations worldwide
- [`tw_weather`](../tw_weather/) — the equivalent record for Taiwan
