-- SegCLR embeddings of H01, the human cortex: what the cell looks like around each point of its skeleton.
ATTACH TABLE datasets.segclr_h01 UUID '73bae8cf-50da-5e6a-a9e3-b8f14c82e67c'
(
    segment_id UInt64 COMMENT 'c3 segment, as in h01_segments and h01_synapses',
    node_id UInt32 COMMENT 'Skeleton node the point was taken from: unique within a segment, with gaps',
    x UInt32 COMMENT 'Position in nanometers', y UInt32, z UInt32,
    embedding Array(Float32) COMMENT '64 values, not normalized' CODEC(ZSTD(1))
)
ENGINE = MergeTree
ORDER BY (segment_id, node_id)
-- A row is about 260 bytes, so a granule is kept short: reading one small segment should not read megabytes.
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000, index_granularity = 2048;
