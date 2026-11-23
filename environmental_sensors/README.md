# Sensor.Community environmental sensors — citizen-run air quality readings worldwide

Over 20 billion measurements from the [Sensor.Community](https://sensor.community/) network of citizen-owned
air quality and weather sensors (particulate matter PM1/PM2.5/PM10, temperature, humidity, pressure), since
October 2015, from tens of thousands of locations mostly in Europe.

- Source: https://archive.sensor.community/ (daily CSV files per sensor)
- History to February 2023: copied from a ClickHouse Cloud service that holds it already parsed
  (October 2015 to August 2021), and from the monthly mirror
  https://clickhouse-public-datasets.s3.amazonaws.com/sensors/monthly/ (September 2021 to February 2023).
  The Cloud copy stores `sensor_id` as UInt16, and Sensor.Community ids passed 65535 in September 2021,
  so from then on it holds distinct sensors under one id; the mirror has the real ones. Every month is
  checked against the Cloud copy's row count. See `lib.sh`.
- From March 2023: the daily archive.
- License: Database Contents License (DbCL) 1.0
- Raw daily archives mirrored at `raw/environmental_sensors/archive/<date>.tar.zst` (March 2023 onwards)
- Updates: daily

Noise (`laerm`) and radiation sensors are not included: none of their measurements are columns of this
table. Sensor types not listed in the `sensor_type` enum are stored as `other`.

## Tables

| Table | Rows | Description |
|---|---|---|
| `sensors` | 20 B+ | One row per measurement; columns not measured by a sensor type are 0 |

## Example queries

See [`queries/`](queries/).
