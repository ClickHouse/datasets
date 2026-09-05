# NOAA ISD: Integrated Surface Database archive (1901-2025)

Hourly surface weather observations from land stations, ships and buoys worldwide, decoded from the
packed ISD format into typed columns (wind, temperature, dew point, pressure, visibility, clouds,
precipitation, snow, sea surface temperature). ISD was retired on 2025-08-28 and replaced by GHCNh
(dataset `noaa_ghcnh`); this is the complete archive.

- Source: https://registry.opendata.aws/noaa-global-hourly/ (`s3://noaa-global-hourly-pds/<year>/<station>.csv`); public domain
- Updates: none (archive)

## Tables

| Table | Rows | Description |
|---|---|---|
| `isd` | 3.8 B | One row per observation; missing values are NULL |
| `isd_stations` | 30 k | Per-station means (temperature, wind, pressure) and observation counts |

## Example queries

See [`queries/`](queries/).
