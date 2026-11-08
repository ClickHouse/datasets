# GOES GLM lightning — every flash the satellite sees over the Americas

Every lightning flash detected by the Geostationary Lightning Mapper on the GOES-East satellite over the
Americas and the surrounding oceans: time (20-second granule), location, radiant energy and footprint area.
Tens of millions of flashes per month.

- Source: https://registry.opendata.aws/noaa-goes/ (`s3://noaa-goes16/GLM-L2-LCFA/` until 2025-04-07, `s3://noaa-goes19/GLM-L2-LCFA/` since; NetCDF granules every 20 s); public domain
- Updates: hourly (granules are decoded with Python netCDF4 on the ingest host)

## Tables

| Table | Rows | Description |
|---|---|---|
| `glm_lightning` | growing | One row per flash |

## Example queries

See [`queries/`](queries/).
