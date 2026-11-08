# USGS earthquakes — every located seismic event in the global catalog

The global earthquake catalog of the USGS and the Advanced National Seismic System: every located
seismic event since 1900, with origin time, position, depth, magnitude and how each of those was
determined. It is not only earthquakes — quarry blasts, explosions, ice quakes and landslides are in
there too, distinguished by `type`.

- Source: https://earthquake.usgs.gov/fdsnws/event/1/ (FDSN event web service, CSV)
- Updates: hourly, reloading a trailing 30-day window
- License: public domain (work of the United States government)

## Tables

| Table | Rows | Description |
|---|---|---|
| `usgs_earthquakes` | ~4.9 M | one event: `time`, `latitude`/`longitude`/`depth`, `mag` and `magType`, the network and contributor that produced it, the error estimates, and `status` (`reviewed` once a human has looked at it) |

`mercator_x` and `mercator_y` are materialized from the coordinates with minmax indices, so a map tile
is a range scan, and there is a minmax index on `mag`.

## Why ReplacingMergeTree

The catalog is revised in place. An event first appears within minutes as an automatic solution, and
then its magnitude is recomputed, its location refined and its `status` moved to `reviewed` — sometimes
weeks later. The service returns the same `id` with a later `updated`, so the table is a
`ReplacingMergeTree(updated)` ordered by `(time, id)` and the hourly update reloads the last 30 days
rather than only what is new. One consequence of ordering by `time` first — which is what makes a time
range an index scan — is that a revision which moves an event's origin time, even by milliseconds,
lands as a second row instead of replacing the first. That is about 50 events in 4.9 M. Use `FINAL` when a query must not see a superseded revision; for
aggregates over long periods the difference is immaterial.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table usgs_earthquakes`.

## Example queries

See [`queries/`](queries/).
