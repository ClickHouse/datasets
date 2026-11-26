# MBTA GTFS schedules — every Boston transit timetable since 2009

Every GTFS schedule the Massachusetts Bay Transportation Authority has published since March 2009: routes,
stops, trips, every scheduled arrival and departure (stop_times), service calendars, shapes, stations'
pathways and facilities, and fares — 1,045 schedule versions, about 230 million stop times. It is the static
counterpart of [`gtfs`](../gtfs/), the live vehicle positions of the same network, and shares its `route_id`,
`trip_id` and `stop_id` values.

- Source: [MBTA LAMP GTFS archive](https://performancedata.mbta.com/) (`lamp/gtfs_archive/<year>/<file>.parquet`),
  compiled by the MBTA's LAMP team from every GTFS feed the MBTA has issued. **Data provided by MassDOT**, redistributed
  under the [MassDOT Developers License Agreement](https://www.mass.gov/files/documents/2017/10/27/develop_license_agree_0.pdf).
- Updates: daily. LAMP rewrites the current year's files every night; a table is rebuilt only when one of its
  source files has changed (tracked by ETag in `mbta_gtfs_files`).

## How a record is dated

The archive does not repeat a record once per schedule version. Each row carries **`gtfs_active_date`** and
**`gtfs_end_date`**: the span of service dates over which the record was part of the schedule in effect.
To get the schedule as it stood on one day:

```sql
SELECT ... FROM mbta_gtfs_trips WHERE gtfs_active_date <= '2019-07-04' AND gtfs_end_date >= '2019-07-04'
```

Things to know:

- A version comes into effect the day after it was published (`feed_info.feed_version` carries the publish
  time). A version superseded on the day it was published has `gtfs_end_date` one day before
  `gtfs_active_date`, and so matches no date.
- The newest version is treated as in effect for a year after it was published, so the current schedule can be
  queried for future dates.
- The source is split into one file per year, and a span crossing New Year is cut in two, one row per year
  (`archive_year`). The pieces never overlap, so a filter by date needs no deduplication.
- Not every file exists every year: the MBTA added files over time (`directions`, `facilities`, `pathways`,
  `route_patterns` from 2018; GTFS-Fares v2 tables from 2023). Columns of a file the MBTA did not fill in a
  given year are NULL, or empty for strings.
- Thirteen rows across the 2009, 2010 and 2017 files are entirely empty — blank lines in the original
  feeds, carried through by the archive. They are kept so that every year matches its source file exactly.
- `arrival_time` and `departure_time` are GTFS times, `HH:MM:SS` from the start of the service day, and run
  past `24:00:00` for trips after midnight.

## Tables

| Table | Description |
|---|---|
| `mbta_gtfs_stop_times` | Scheduled arrival and departure of every trip at every stop |
| `mbta_gtfs_trips` | Trips: route, service pattern, direction, shape |
| `mbta_gtfs_routes`, `mbta_gtfs_lines` | Routes (bus, subway, light rail, commuter rail, ferry) and the lines grouping them |
| `mbta_gtfs_stops` | Stops, platforms, stations and entrances |
| `mbta_gtfs_calendar`, `mbta_gtfs_calendar_dates`, `mbta_gtfs_calendar_attributes` | Weekly service patterns, exceptions and their descriptions |
| `mbta_gtfs_shapes` | Geographic paths of the trips |
| `mbta_gtfs_feed_info` | One row per schedule version |
| `mbta_gtfs_route_patterns`, `mbta_gtfs_directions`, `mbta_gtfs_multi_route_trips`, `mbta_gtfs_checkpoints` | MBTA extensions describing routes and trips |
| `mbta_gtfs_transfers`, `mbta_gtfs_pathways`, `mbta_gtfs_levels`, `mbta_gtfs_facilities`, `mbta_gtfs_facilities_properties`, `mbta_gtfs_facilities_properties_definitions` | Transfers, station layouts and facilities |
| `mbta_gtfs_fare_*`, `mbta_gtfs_areas`, `mbta_gtfs_stop_areas`, `mbta_gtfs_timeframes` | GTFS-Fares v2 (from 2023) |
| `mbta_gtfs_agency`, `mbta_gtfs_linked_datasets`, `mbta_gtfs_trips_properties`, `mbta_gtfs_trips_properties_definitions` | Agency, realtime feed links, trip properties |
| `mbta_gtfs_files` | Ledger: each source parquet file, its ETag and the rows loaded from it |

## Example queries

See [`queries/`](queries/).
