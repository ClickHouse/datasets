# GTFS-Realtime vehicle positions — buses, trains and ferries, polled every 15 seconds

Live positions of public-transit vehicles (buses, trains, ferries) polled every 15 seconds from
[GTFS-Realtime](https://gtfs.org/realtime/) VehiclePositions feeds. The default feed is the MBTA (Boston), which
needs no API key; add more agencies with `GTFS_FEEDS="name=url,..."` in config.env (many agencies require a free key).

- Source: agency GTFS-RT feeds (default https://cdn.mbta.com/realtime/VehiclePositions.pb); data (c) the respective agencies
- Updates: continuous (daemon), written in five-minute batches; no history before the collector started
  (2026-11-26). The MBTA keeps no archive of past vehicle positions — its LAMP project publishes derived
  subway performance data and the static schedules, not the realtime feed — so there is nothing to backfill.

A feed is a snapshot, so a vehicle that has not reported since the previous poll appears again with the same
timestamp; only reports with a new timestamp are stored, one row per vehicle per report. Fields a feed does
not fill are NULL (or empty for strings) — MBTA buses report no speed, so `speed` is mostly NULL. Reports
more than 90 minutes old when polled (a parked vehicle's last position, kept in the feed for hours) are skipped.

## Tables

| Table | Rows | Description |
|---|---|---|
| `gtfs_vehicle_positions` | growing, ~7 M a day | One row per vehicle report: position, trip, stop, status, occupancy |

The timetables these vehicles run are in [`mbta_gtfs`](../mbta_gtfs/): every MBTA schedule since 2009, with
the same `route_id`, `trip_id` and `stop_id` values.

## The network, drawn by ClickHouse

Three of the example queries render images on the server — `FORMAT PNG`, no client-side plotting:

```bash
clickhouse client --database datasets --queries-file gtfs/queries/04_network_map.sql    > network.png
clickhouse client --database datasets --queries-file gtfs/queries/05_speed_map.sql      > speed.png
clickhouse client --database datasets --queries-file gtfs/queries/06_a_day_in_motion.sql > day.png
```

The pictures below were rendered on the collector's first evening, 26 November 2026 (Thanksgiving), from
its first three and a half hours; the queries take the last 24 hours, so they fill in as the table grows.

![The MBTA network drawn from its vehicles' positions](images/network.png)

Every vehicle's path over the last 24 hours, consecutive reports joined into lines, in the colours of
the lines: Red, Orange, Blue and Green, commuter rail in purple out to Providence, Worcester and
Newburyport, ferries in cyan, buses in yellow. Nothing but the positions goes into it — no map, no shapes.

![Median speed of transit vehicles through central Boston](images/speed.png)

The speed a passenger gets: the median, through each pixel, of the speed between consecutive reports of
every vehicle — red is crawling, yellow about 25 km/h, green 50 km/h and over. The feed's own `speed`
field is empty for most buses, so it is measured from the positions instead. Downtown and the bus
corridors are red and orange; the rapid transit and commuter rail are green; the red spots are terminals
and the busiest stops, where vehicles wait.

![The network in motion, one frame per ten minutes](images/day.png)

An animated PNG: one frame per ten minutes, every vehicle a dot with a faint trail, and a bar along the
bottom for the time. Rows with a `t` column are frames — see the comments in the query.

## Example queries

See [`queries/`](queries/).
