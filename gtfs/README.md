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

## Example queries

See [`queries/`](queries/).
