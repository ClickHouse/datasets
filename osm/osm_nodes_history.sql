-- OpenStreetMap full history: every version of every node ever recorded (9.5 billion), so the growth of the map can be replayed.
ATTACH TABLE datasets.osm_nodes_history UUID 'cc7937f4-78a7-5c8d-b397-e5820f42b6a9'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    id UInt64,
    lat Float64,
    lon Float64,
    timestamp DateTime,
    changeset UInt64,
    uid UInt32,
    user String,
    version UInt32,
    visible Bool,
    tags Map(LowCardinality(String), String),
    name String MATERIALIZED tags['name'],
    amenity LowCardinality(String) MATERIALIZED tags['amenity'],
    highway LowCardinality(String) MATERIALIZED tags['highway'],
    natural LowCardinality(String) MATERIALIZED tags['natural'],
    power LowCardinality(String) MATERIALIZED tags['power']
)
ENGINE = MergeTree
PARTITION BY intDiv(mercator_x, 536870912)
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
