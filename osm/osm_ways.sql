-- OpenStreetMap ways: every road, path, railway, river, building outline and boundary segment of the planet, as the ordered list of node ids it passes through. Join `nodes` to osm_nodes.id for the geometry; two ways sharing a node id are connected there. (c) OpenStreetMap contributors, ODbL 1.0.
ATTACH TABLE datasets.osm_ways UUID '5a4c19ca-d157-5f62-964d-3522609ab37a'
(
    id UInt64,
    nodes Array(UInt64) COMMENT 'node ids in order along the way; a closed way (area) repeats the first node at the end',
    timestamp DateTime,
    changeset UInt64,
    uid UInt32,
    user String,
    version UInt32,
    tags Map(LowCardinality(String), String),
    name String MATERIALIZED tags['name'],
    highway LowCardinality(String) MATERIALIZED tags['highway'],
    building LowCardinality(String) MATERIALIZED tags['building'],
    railway LowCardinality(String) MATERIALIZED tags['railway'],
    waterway LowCardinality(String) MATERIALIZED tags['waterway'],
    landuse LowCardinality(String) MATERIALIZED tags['landuse'],
    natural LowCardinality(String) MATERIALIZED tags['natural'],
    amenity LowCardinality(String) MATERIALIZED tags['amenity'],
    leisure LowCardinality(String) MATERIALIZED tags['leisure'],
    barrier LowCardinality(String) MATERIALIZED tags['barrier'],
    power LowCardinality(String) MATERIALIZED tags['power'],
    boundary LowCardinality(String) MATERIALIZED tags['boundary'],
    service LowCardinality(String) MATERIALIZED tags['service'],
    oneway LowCardinality(String) MATERIALIZED tags['oneway'],
    junction LowCardinality(String) MATERIALIZED tags['junction'],
    access LowCardinality(String) MATERIALIZED tags['access'],
    surface LowCardinality(String) MATERIALIZED tags['surface'],
    maxspeed LowCardinality(String) MATERIALIZED tags['maxspeed'],
    lanes LowCardinality(String) MATERIALIZED tags['lanes'],
    ref String MATERIALIZED tags['ref'],
    bridge LowCardinality(String) MATERIALIZED tags['bridge'],
    tunnel LowCardinality(String) MATERIALIZED tags['tunnel'],
    layer LowCardinality(String) MATERIALIZED tags['layer']
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
