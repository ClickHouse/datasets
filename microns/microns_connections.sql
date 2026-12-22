-- MICrONS: the connectivity graph of minnie65 at v1300: one row per (presynaptic, postsynaptic) pair of
-- segments, with the nucleus of each side when the segment has exactly one. Pairs with both nuclei
-- are cell-to-cell connections; the rest involve axon and dendrite fragments.
ATTACH TABLE datasets.microns_connections UUID 'e4a1c7f2-fe70-5abb-8278-83dac8c8515d'
(
    pre_root_id UInt64,
    post_root_id UInt64,
    synapses UInt32 COMMENT 'Number of synapses',
    size UInt64 COMMENT 'Sum of the cleft sizes, voxels',
    pre_nucleus_id Int32 COMMENT 'microns_nuclei.nucleus_id of the presynaptic cell; -1 if none',
    post_nucleus_id Int32 COMMENT 'microns_nuclei.nucleus_id of the postsynaptic cell; -1 if none',
    PROJECTION by_post (SELECT * ORDER BY post_root_id, pre_root_id)
)
ENGINE = MergeTree
ORDER BY (pre_root_id, post_root_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
