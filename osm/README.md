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

## Drawing it

Every picture here is the result of one query with `FORMAT PNG`, and each takes a few seconds. There is no map
underneath: the nodes and the road segments are the map. The idea is from
[adsb.exposed](https://adsb.exposed/?dataset=OSM), where the same data is an interactive map.

```bash
clickhouse client --database datasets --queries-file osm/queries/14_every_node.sql                > world.png
clickhouse client --database datasets --queries-file osm/queries/15_freshness.sql                 > freshness.png
clickhouse client --database datasets --queries-file osm/queries/16_growth_of_the_map.sql         > growth.png
clickhouse client --database datasets --queries-file osm/queries/17_mappers.sql                   > mappers.png
clickhouse client --database datasets --queries-file osm/queries/18_power_grid_map.sql            > power.png
clickhouse client --database datasets --queries-file osm/queries/19_religions.sql                 > religions.png
clickhouse client --database datasets --queries-file osm/queries/20_street_directions.sql         > streets.png
clickhouse client --database datasets --queries-file osm/queries/21_roads_of_paris.sql            > roads.png
clickhouse client --database datasets --queries-file osm/queries/22_trees_and_lamps_of_paris.sql  > trees.png
```

![every OpenStreetMap node on Earth](images/world.png)

Every node of the table, 11 billion of them. The rectangles in Canada are the sheets of an import that is not
complete, and the circles in the oceans are the territorial waters around the islands.

![the age of the map](images/freshness.png)

The average time of the last edit: blue is around 2010, orange is around 2020, and yellow is the last few years. The
blue in the United States is the import of roads of 2007 and 2008, where nobody has touched it since.

![twenty years of OpenStreetMap](images/growth.png)

One frame per year, from 2007 to 2026. The nodes added in the year are orange, and the earlier ones are blue.

![Europe coloured by mapper](images/mappers.png)

Every mapper has a colour. A clear colour is the work of one person or one import, and grey is the work of many.

![the power grid of Europe](images/power.png)

Transmission towers are cyan, poles are dark blue, and generators are orange, such as the wind farms in the North Sea and
the solar panels on the roofs of Britain.

![places of worship by religion](images/religions.png)

Places of worship: Christian is blue, Muslim is green, Buddhist is yellow, Hindu is orange, Shinto is red, Taoist is
magenta, Jewish is white, and Sikh is cyan.

![the direction of the streets in six cities](images/streets.png)

The direction of the streets in Chicago, New York and Barcelona (above), Paris, Tokyo and London (below). The streets of
one grid have one colour.

![the roads of Paris by class](images/roads.png)

The roads of Paris from `osm_road_edges`: motorways and trunk roads are red, primary and secondary roads are orange,
streets are light grey, cycleways are green, and footpaths are blue.

![the trees and the street lamps of Paris](images/trees.png)

The trees of Paris are green, the street lamps are orange, and the streets with both are yellow.

## Example queries

See [`queries/`](queries/).
