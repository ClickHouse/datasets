-- OpenStreetMap: every node of the planet (10.7 billion), with tags. Untagged nodes trace the geometry of ways, so a density plot draws the map itself. (c) OpenStreetMap contributors, ODbL 1.0.
ATTACH TABLE datasets.osm_nodes UUID 'e4b14546-9021-5f2e-9674-c9a1b25bfd2d'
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
    tags Map(LowCardinality(String), String),
    name String MATERIALIZED tags['name'],
    amenity LowCardinality(String) MATERIALIZED tags['amenity'],
    shop LowCardinality(String) MATERIALIZED tags['shop'],
    highway LowCardinality(String) MATERIALIZED tags['highway'],
    natural LowCardinality(String) MATERIALIZED tags['natural'],
    tourism LowCardinality(String) MATERIALIZED tags['tourism'],
    leisure LowCardinality(String) MATERIALIZED tags['leisure'],
    historic LowCardinality(String) MATERIALIZED tags['historic'],
    railway LowCardinality(String) MATERIALIZED tags['railway'],
    power LowCardinality(String) MATERIALIZED tags['power'],
    barrier LowCardinality(String) MATERIALIZED tags['barrier'],
    man_made LowCardinality(String) MATERIALIZED tags['man_made'],
    place LowCardinality(String) MATERIALIZED tags['place'],
    public_transport LowCardinality(String) MATERIALIZED tags['public_transport'],
    emergency LowCardinality(String) MATERIALIZED tags['emergency'],
    entrance LowCardinality(String) MATERIALIZED tags['entrance'],
    crossing LowCardinality(String) MATERIALIZED tags['crossing'],
    religion LowCardinality(String) MATERIALIZED tags['religion'],
    sport LowCardinality(String) MATERIALIZED tags['sport'],
    office LowCardinality(String) MATERIALIZED tags['office']
)
ENGINE = MergeTree
PARTITION BY intDiv(mercator_x, 536870912)
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
