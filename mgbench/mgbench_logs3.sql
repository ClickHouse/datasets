-- MgBench: IoT sensor events from a building.
ATTACH TABLE datasets.mgbench_logs3 UUID 'bc6e61ff-509f-56c6-9b56-ba47f64d6485'
(
    log_time DateTime64,
    device_id FixedString(15),
    device_name LowCardinality(String),
    device_type LowCardinality(String),
    device_floor UInt8,
    event_type LowCardinality(String),
    event_unit FixedString(1),
    event_value Nullable(Float32)
)
ENGINE = MergeTree
ORDER BY (event_type, log_time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
