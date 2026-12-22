-- Hemibrain: every synapse (v1.2): the published pairs of sites, joined to the bodies they are on.
-- Positions are voxels of 8 nm.
ATTACH TABLE datasets.flyem_hemibrain_synapses UUID '907751a0-df40-5104-b756-fc14c880b369'
(
    body_pre UInt64, body_post UInt64,
    region LowCardinality(String) COMMENT 'Neuropil of the postsynaptic side',
    x_pre UInt32, y_pre UInt32, z_pre UInt32, conf_pre Float32,
    x_post UInt32, y_post UInt32, z_post UInt32, conf_post Float32,
    type_pre LowCardinality(String), type_post LowCardinality(String),
    PROJECTION by_post (SELECT * ORDER BY body_post, body_pre)
)
ENGINE = MergeTree
ORDER BY (body_pre, body_post, x_pre, y_pre, z_pre)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
