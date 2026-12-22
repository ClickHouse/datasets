-- Male CNS: the complete connection graph, one row per connected pair of segments.
ATTACH TABLE datasets.flyem_malecns_connections UUID '297ee1a4-3809-5dd0-9af4-f3a251e5508f'
(
    body_pre UInt64, body_post UInt64,
    weight UInt32 COMMENT 'Number of synapses',
    axon_dendrite UInt32, axon_axon UInt32, dendrite_dendrite UInt32, dendrite_axon UInt32,
    PROJECTION by_post (SELECT * ORDER BY body_post, body_pre)
)
ENGINE = MergeTree
ORDER BY (body_pre, body_post)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
