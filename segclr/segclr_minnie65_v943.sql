-- SegCLR embeddings of MICrONS minnie65, the mouse visual cortex, on the segmentation of materialization 943: a newer and wider model than v343.
ATTACH TABLE datasets.segclr_minnie65_v943 UUID 'e49a8feb-bcac-5596-81a4-1d2a9299e62f'
(
    segment_id UInt64 COMMENT 'Root id at materialization 943',
    node_id UInt32 COMMENT 'Skeleton node the point was taken from: unique within a segment, with gaps',
    x UInt32 COMMENT 'Position in nanometers', y UInt32, z UInt32,
    embedding Array(Float32) COMMENT '128 values, not normalized' CODEC(ZSTD(1))
)
ENGINE = MergeTree
ORDER BY (segment_id, node_id)
-- A row is about 500 bytes, so a granule is kept short: reading one small segment should not read megabytes.
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000, index_granularity = 2048;
