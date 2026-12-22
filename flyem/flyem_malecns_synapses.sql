-- Male CNS: every synapse, one row per pair of a presynaptic site and a postsynaptic one. One presynaptic site
-- faces several postsynaptic ones, so it repeats. Positions are voxels of 8 nm.
ATTACH TABLE datasets.flyem_malecns_synapses UUID 'db3b24dc-715a-55f6-a5b9-b69801bf209d'
(
    body_pre UInt64, body_post UInt64,
    region LowCardinality(String) COMMENT 'Neuropil of the postsynaptic side',
    x_pre UInt32, y_pre UInt32, z_pre UInt32, conf_pre Float32,
    x_post UInt32, y_post UInt32, z_post UInt32, conf_post Float32,
    compartment_pre LowCardinality(String), compartment_post LowCardinality(String),
    PROJECTION by_post (SELECT * ORDER BY body_post, body_pre)
)
ENGINE = MergeTree
ORDER BY (body_pre, body_post, x_pre, y_pre, z_pre)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
