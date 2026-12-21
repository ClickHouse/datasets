-- OpenStreetMap relations: the groupings of nodes, ways and other relations into routes (bus, road, hiking), multipolygons, administrative boundaries, turn restrictions and more, each member with its role. (c) OpenStreetMap contributors, ODbL 1.0.
ATTACH TABLE datasets.osm_relations UUID '776a04ac-a49f-55f6-9a57-f18bed6ce4bc'
(
    id UInt64,
    members Array(Tuple(type LowCardinality(String), ref UInt64, role LowCardinality(String))) COMMENT 'in order; type is node, way or relation, ref is the id in osm_nodes, osm_ways or osm_relations',
    timestamp DateTime,
    changeset UInt64,
    uid UInt32,
    user String,
    version UInt32,
    tags Map(LowCardinality(String), String),
    type LowCardinality(String) MATERIALIZED tags['type'] COMMENT 'the relation type tag: multipolygon, route, boundary, restriction, ...',
    name String MATERIALIZED tags['name'],
    route LowCardinality(String) MATERIALIZED tags['route'],
    boundary LowCardinality(String) MATERIALIZED tags['boundary'],
    admin_level LowCardinality(String) MATERIALIZED tags['admin_level'],
    restriction LowCardinality(String) MATERIALIZED tags['restriction'],
    network LowCardinality(String) MATERIALIZED tags['network'],
    ref String MATERIALIZED tags['ref']
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
