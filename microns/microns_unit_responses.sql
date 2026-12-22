-- MICrONS: the response of every unit of microns_units to the same 75,000 video frames (41 minutes at
-- 30 Hz), computed by the digital twin. responses[i] is the response to frame i - 1 of microns_stimulus.
ATTACH TABLE datasets.microns_unit_responses UUID 'd444871e-d6fa-59f0-aca2-7d3aaa8f37c0'
(
    session UInt8, scan_idx UInt8, unit_id UInt32,
    responses Array(Float32) CODEC(ZSTD(1)) COMMENT '75,000 values, one per frame'
)
ENGINE = MergeTree
ORDER BY (session, scan_idx, unit_id)
SETTINGS disk = 'datasets', index_granularity = 64, refresh_parts_interval = 2592000;
