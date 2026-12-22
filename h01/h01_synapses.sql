-- H01: the synapses detected in a cubic millimeter fragment of human temporal cortex (c3 segmentation).
-- Positions are voxels of 4 x 4 x 33 nm.
ATTACH TABLE datasets.h01_synapses UUID 'ea42fe62-67ba-5f29-9ea9-98face9ed397'
(
    pre_segment_id UInt64 COMMENT 'c3 segment of the presynaptic side; 0 if none',
    post_segment_id UInt64 COMMENT 'c3 segment of the postsynaptic side; 0 if none',
    type UInt8 COMMENT '1 inhibitory, 2 excitatory (inferred, see the README)',
    confidence Float32,
    x UInt32, y UInt32, z UInt32,
    size_x UInt16 COMMENT 'Bounding box', size_y UInt16, size_z UInt16,
    pre_site_id UInt64, pre_base_segment_id UInt64 COMMENT 'Base supervoxel',
    pre_class LowCardinality(String) COMMENT 'AXON, DENDRITE, SOMA, AIS, ...',
    pre_x UInt32, pre_y UInt32, pre_z UInt32,
    post_site_id UInt64, post_base_segment_id UInt64,
    post_class LowCardinality(String),
    post_x UInt32, post_y UInt32, post_z UInt32,
    PROJECTION by_post (SELECT * ORDER BY post_segment_id, pre_segment_id)
)
ENGINE = MergeTree
ORDER BY (pre_segment_id, post_segment_id, pre_site_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
