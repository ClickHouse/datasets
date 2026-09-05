# NOAA GHCNh: global hourly weather observations

The Global Historical Climatology Network hourly dataset from NOAA's National Centers for Environmental
Information: hourly (and sub-hourly) surface observations of temperature, dew point, pressure, wind,
visibility, cloud cover, precipitation and snow from about 39 thousand stations worldwide since 1901,
billions of observations, updated daily. GHCNh replaced the Integrated Surface Database (ISD) in 2025
(see the `noaa_isd` dataset for the archived ISD).

- Source: https://www.ncei.noaa.gov/products/global-historical-climatology-network-hourly (by-year PSV files per station); public domain
- Updates: daily reload of the current year (ReplacingMergeTree; superseded rows disappear on merge)
- Visualization: the "Weather" layer of https://adsb.exposed/

## Tables

| Table | Rows | Description |
|---|---|---|
| `ghcnh` | 7 B+ | One row per station and observation time, decoded SI values, NULL where not measured |

## Example queries

See [`queries/`](queries/).
