# Sensor.Community environmental sensors — citizen-run air quality readings worldwide

Over 20 billion measurements from the [Sensor.Community](https://sensor.community/) network of citizen-owned
air quality and weather sensors (particulate matter PM1/PM2.5/PM10, temperature, humidity, pressure), since
October 2015, from tens of thousands of locations mostly in Europe.

- Source: https://archive.sensor.community/ (daily CSV files per sensor); months up to 2023 from the mirror
  https://clickhouse-public-datasets.s3.amazonaws.com/sensors/monthly/
- License: Database Contents License (DbCL) 1.0
- Raw daily archives mirrored at `raw/environmental_sensors/archive/<date>.tar.zst`
- Updates: daily

## Tables

| Table | Rows | Description |
|---|---|---|
| `sensors` | 20 B+ | One row per measurement; columns not measured by a sensor type are 0 |

## Example queries

See [`queries/`](queries/).
