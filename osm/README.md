# OpenStreetMap nodes — all 10.7 billion of them, with tags, authors and timestamps

All 10.7 billion nodes of the OpenStreetMap planet with their tags, positions, authors and timestamps, plus the
full history of every node version (9.5 billion). Only nodes are loaded (ways and relations have no coordinates);
untagged nodes are kept because they trace the geometry of roads, buildings and coastlines, so a density
visualization draws the world map by itself (see the OSM layers on https://adsb.exposed/).

- Source: https://registry.opendata.aws/osm/ (`s3://osm-pds/planet/planet-latest.orc`, weekly, 130 GB;
  `s3://osm-pds/planet-history/history-latest.orc`, 218 GB)
- License: (c) OpenStreetMap contributors, ODbL 1.0
- Updates: weekly rebuild of the nodes when a new export appears; monthly for the history

## Tables

| Table | Rows | Description |
|---|---|---|
| `osm_nodes` | 10.7 B | Current nodes; frequent tag keys are materialized columns, `tags` has everything |
| `osm_nodes_sample10` / `osm_nodes_sample100` | 10% / 1% | Random samples |
| `osm_nodes_history` | 9.5 B | Every node version ever |

## Example queries

See [`queries/`](queries/).
