# NOAA GHCN-Daily — daily weather from 120 thousand land stations worldwide

Daily weather observations (temperature, precipitation, snow, wind, weather type) from about 120 thousand
land stations worldwide since 1750, over 1.1 billion station-days. The per-measurement source rows are
pivoted into one row per station and day, quality-flagged values are dropped, and each row is enriched
with the station coordinates, elevation and name.

- Source: https://registry.opendata.aws/noaa-ghcn/ (`s3://noaa-ghcn-pds/csv.gz/<year>.csv.gz`, updated daily)
- Updates: daily (the current year is reloaded; ReplacingMergeTree keyed by station and date, use FINAL for exact results while merges catch up)
- Blog: https://clickhouse.com/blog/real-world-data-noaa-climate-data
- Citation: Menne, M.J., et al., 2012: Global Historical Climatology Network - Daily (GHCN-Daily), Version 3. NOAA NCEI. http://doi.org/10.7289/V5D21VHZ

## Tables

| Table | Rows | Description |
|---|---|---|
| `noaa` | 1.1 B | One row per station and day; values in tenths of units as in the source |
| `noaa_stations` | 129 k | Station metadata with coordinates |
| `noaa_ski_resorts` | 364 | US ski resorts with elevation, size and coordinates, to join with the stations |

`noaa_ski_resorts` doesn't come from NOAA. It is a [list](https://gist.github.com/gingerwizard/dd022f754fd128fdaf270e58fa052e35)
made for the ClickHouse documentation, and it isn't updated. Resorts that it places outside their own state
are kept with `lat` and `lon` set to NULL.

## Example queries

See [`queries/`](queries/): record temperatures, snowiest ski resorts, a warming trend, the wettest places.
