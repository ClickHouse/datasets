-- The OpenStreetMap road network as a graph: one row per segment between consecutive nodes of every highway=* way, with both endpoints' coordinates and the segment length, sorted spatially so the network of any area is a cheap range read. Nodes are vertices; segments sharing a node id meet there. Derived from osm_ways and osm_nodes. (c) OpenStreetMap contributors, ODbL 1.0.
ATTACH TABLE datasets.osm_road_edges UUID 'bc7764cd-fc21-581e-8d1f-4ba8a040ebcb'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((from_lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(from_lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    way_id UInt64 COMMENT 'osm_ways.id',
    seq UInt32 COMMENT 'position of the segment along the way, from 1',
    from_node UInt64,
    to_node UInt64,
    from_lat Float64,
    from_lon Float64,
    to_lat Float64,
    to_lon Float64,
    length_m Float32 COMMENT 'great-circle length of the segment in metres',
    highway LowCardinality(String) COMMENT 'the way''s highway tag: motorway, primary, residential, footway, ...',
    oneway LowCardinality(String) COMMENT 'the way''s oneway tag as written: yes, no, -1 (against the node order), empty when untagged',
    junction LowCardinality(String),
    maxspeed LowCardinality(String),
    access LowCardinality(String),
    name String
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), way_id, seq)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
