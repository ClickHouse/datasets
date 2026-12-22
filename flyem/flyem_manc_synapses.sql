-- MANC: every synapse of the male ventral nerve cord (v1.2), at any confidence. Positions are voxels of 8 nm.
ATTACH TABLE datasets.flyem_manc_synapses UUID 'b68a808c-051e-52f9-8519-e48f902c2235'
(
    body_pre UInt64, body_post UInt64,
    region LowCardinality(String) COMMENT 'Neuropil of the postsynaptic side',
    x_pre UInt32, y_pre UInt32, z_pre UInt32, conf_pre Float32,
    x_post UInt32, y_post UInt32, z_post UInt32, conf_post Float32,
    PROJECTION by_post (SELECT * ORDER BY body_post, body_pre)
)
ENGINE = MergeTree
ORDER BY (body_pre, body_post, x_pre, y_pre, z_pre)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
