# AIS — 18.6 billion ship position reports, worldwide

Every AIS position report two feeds have collected: 18,639,274,544 of them, one row per message
received, plus 3.46 billion vessel-name broadcasts. Ships transmit their position, speed and
heading continuously over VHF, and shore stations and satellites listen; this is what they heard.

- **AISHub** — the global community feed, 15.5 billion reports from 2024-03-08 to 2026-11-15. Terrestrial
  receivers, so coverage is coastal, inland and near-shore rather than mid-ocean.
- **NOAA MarineCadastre** — the US coastal archive, 3.1 billion reports, 2024 only.

2024 is seen by both, which makes it the year where the same waters appear twice through
different receivers.

## Tables

| Table | Rows | Description |
|---|---|---|
| `ais_positions` | 18,639,274,544 | one row per position report: time, position, speed, course, heading, navigation status |
| `ais_vessel_names` | 3,460,346,945 | name broadcasts (AIS message types 5 and 24), a history rather than a lookup |

## The two tables are shaped for different questions

`ais_positions` is sorted by `mortonEncode(mercator_x, mercator_y)` — a space-filling curve over
Web Mercator — with `minmax` indexes on both coordinates. A bounding box is therefore a short list
of granules, and [`queries/06_render_a_map_tile.sql`](queries/06_render_a_map_tile.sql) draws the
world's shipping lanes as a PNG without reading the table. The price is that anything keyed on a
single vessel is a scan; [`queries/04_ship_track.sql`](queries/04_ship_track.sql) says so where it
costs.

`ais_vessel_names` is sorted by `(mmsi, timestamp)` instead, because that is how you use it. A
ship rebroadcasts its name constantly and can rename, so there are billions of repeats — take
`argMax(name, timestamp)` per `mmsi` rather than joining row to row, as
[`queries/03_fastest_ships.sql`](queries/03_fastest_ships.sql) does.

## Things that will catch you out

The table doesn't say which feed a report came from, nor its AIS message type. The upstream table has both,
and the import lost them.

`heading = 511` means *not available*, not north-north-west: it is the AIS sentinel. `nav_status`
is set by the crew rather than derived, so 15 (undefined) is common and "moored" is only as
reliable as the bridge's habit of updating it.

Speeds above about 60 knots are almost always transmission errors rather than fast ships, which is
why the fastest-vessel query bounds the range at both ends.

## Where this comes from

Both feeds are parsed and merged by the pipeline behind
[adsb.exposed](https://adsb.exposed/)'s sister map, and this dataset is imported from the
ClickHouse service it writes to rather than re-derived — `populate/run.sh` copies it in slices of
the source's own sort key. An earlier version of this dataset fetched MarineCadastre's yearly CSVs
directly and never ran; the imported copy is both wider and already parsed.

## Example queries

See [`queries/`](queries/).
