# GTFS-Realtime vehicle positions — buses, trains and ferries, polled every 15 seconds

Live positions of public-transit vehicles (buses, trains, ferries) polled every 15 seconds from
[GTFS-Realtime](https://gtfs.org/realtime/) VehiclePositions feeds. The default feed is the MBTA (Boston), which
needs no API key; add more agencies with `GTFS_FEEDS="name=url,..."` in config.env (many agencies require a free key).

- Source: agency GTFS-RT feeds (default https://cdn.mbta.com/realtime/VehiclePositions.pb); data (c) the respective agencies
- Updates: continuous (daemon); no history before the collector started

## Tables

| Table | Rows | Description |
|---|---|---|
| `gtfs_vehicle_positions` | growing | One row per vehicle per poll |

## Example queries

See [`queries/`](queries/).
