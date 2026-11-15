# New York City taxi trips — every yellow, green and for-hire trip the city publishes

Every yellow, green and for-hire taxi trip New York City publishes: when and where each one
started and ended, how far it went, what it cost and what was tipped. Two generations of it,
because the city changed what it releases halfway through:

- `nyc_taxi_trips`: the classic 1.3 billion yellow and green taxi trips of 2009-2016 **with pickup and dropoff
  coordinates**, enriched with census tracts and neighborhood names (the dataset of Todd W. Schneider's
  [nyc-taxi-data](https://github.com/toddwschneider/nyc-taxi-data) and Mark Litwintschik's benchmarks).
- The monthly TLC trip record files loaded into typed tables, kept up to date: yellow taxis since 2011,
  green taxis since 2014 and high-volume for-hire vehicles (Uber, Lyft, Via, Juno) since February 2019.
  Since mid-2016 locations are taxi zone ids; join with `nyc_taxi_zones`.

- Source: https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page (Parquet); historical table from
  https://clickhouse-public-datasets.s3.amazonaws.com/trips_mergetree/tsv/trips_mergetree.tsv.xz
- Raw TLC files mirrored at `raw/nyc_taxi/tlc/`
- Updates: daily check; TLC publishes each month with about a two-month delay

## Tables

| Table | Rows | Description |
|---|---|---|
| `nyc_taxi_trips` | 1.3 B | 2009-2016 trips with coordinates and census/neighborhood enrichment |
| `nyc_taxi_yellow` | 1.1 B+ | Yellow taxi trips since 2011 (TLC files) |
| `nyc_taxi_green` | 80 M+ | Green taxi trips since 2014 |
| `nyc_taxi_fhvhv` | 1.4 B+ | Uber/Lyft/Via/Juno trips since 2019-02 with fares, driver pay and flags |
| `nyc_taxi_zones` | 265 | Taxi zone lookup |

A few rows per monthly file carry pickup times outside the file's month; they are dropped so that loading can resume from the last loaded month.

## Example queries

See [`queries/`](queries/).
