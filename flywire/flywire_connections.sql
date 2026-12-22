-- FlyWire: connections between proofread neurons (783): one row per (presynaptic, postsynaptic, neuropil).
ATTACH TABLE datasets.flywire_connections UUID 'fd5aee96-ace1-51bb-8510-f7c9910dfb0e'
(
    pre_root_id UInt64, post_root_id UInt64,
    neuropil LowCardinality(String),
    synapses UInt32,
    gaba Float32 COMMENT 'Mean probability over the synapses, as the five below', ach Float32, glut Float32, oct Float32, ser Float32, da Float32,
    PROJECTION by_post (SELECT * ORDER BY post_root_id, pre_root_id, neuropil)
)
ENGINE = MergeTree
ORDER BY (pre_root_id, post_root_id, neuropil)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
