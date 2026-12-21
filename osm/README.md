# OpenStreetMap — 11 billion nodes, 1.2 billion ways, 16 million relations, and the road graph

The whole OpenStreetMap planet: all 11 billion nodes with their tags, positions, authors and timestamps, the full
history of every node version (10 billion), every way (1.2 billion roads, paths, railways, rivers, building
outlines and boundary segments, each the ordered list of node ids it passes through) and every relation (16 million
routes, multipolygons, administrative boundaries and turn restrictions, each with its typed, role-labelled members).

The road network is also provided as a ready-made graph, `osm_road_edges`: one row per segment between consecutive
nodes of every `highway=*` way, with both endpoints' coordinates, the length in metres and the way's `highway`,
`oneway`, `junction`, `maxspeed`, `access` and `name`. Nodes are the vertices; two segments sharing a node id meet
there. It is sorted spatially like `osm_nodes`, so the road network of a city is a cheap range read.

Untagged nodes are kept in `osm_nodes` because they trace the geometry of roads, buildings and coastlines, so a
density visualization draws the world map by itself (see the OSM layers on https://adsb.exposed/).

- Source: https://registry.opendata.aws/osm/ (`s3://osm-pds/planet/planet-latest.orc`, weekly, 130 GB;
  `s3://osm-pds/planet-history/history-latest.orc`, 218 GB)
- License: (c) OpenStreetMap contributors, ODbL 1.0
- Updates: daily, from the OSM replication diffs, for nodes, node history, ways and relations; the road graph is
  updated in the same run, by recomputing the segments of every way the diffs changed or whose nodes they moved

## Tables

| Table | Rows | Description |
|---|---|---|
| `osm_nodes` | 10.7 B | Current nodes; frequent tag keys are materialized columns, `tags` has everything |
| `osm_nodes_sample10` / `osm_nodes_sample100` | 10% / 1% | Random samples |
| `osm_nodes_history` | 10 B | Every node version ever |
| `osm_ways` | 1.24 B | Current ways: `nodes` is the ordered array of node ids (join to `osm_nodes.id` for coordinates); frequent tag keys (`highway`, `building`, `oneway`, ...) are materialized columns |
| `osm_relations` | 16.0 M | Current relations: `members` is an ordered array of `(type, ref, role)`, `type` being `node`, `way` or `relation` |
| `osm_road_edges` | 2.70 B | The road graph: one row per segment of every `highway=*` way, with endpoints, length and the way's routing tags |

`osm_road_edges` has a segment only where both of its nodes are in `osm_nodes`. A way that references a node the
planet does not have (rare), or one beyond the Mercator limit of ±85.05°, is split there rather than bridged.
`highway` includes roads that are not built or not open: `proposed`, `construction`, `abandoned`, `razed`. Proposed
roads are often sketched with a few points, which is why a handful of segments are over 100 km; filter them out for
routing. `oneway = '-1'` means the way is one-way against the order of its nodes; motorways and roundabouts are one-way by
default even when untagged. Ways have no coordinates of their own; `osm_road_edges` is the joined form for roads,
and for anything else (buildings, rivers) join `arrayJoin(nodes)` to `osm_nodes.id`.

## Example queries

See [`queries/`](queries/).
