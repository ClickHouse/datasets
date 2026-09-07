-- The NDBC station list: moored buoys, coastal stations and partner platforms, with their positions.
ATTACH TABLE datasets.ndbc_stations UUID '29ed508d-7e62-5fb5-a34a-a8a1ba166ef9'
(
    station LowCardinality(String),
    name String,
    owner LowCardinality(String),
    program LowCardinality(String),
    type LowCardinality(String),
    lat Float32,
    lon Float32,
    elevation Float32,
    meteorological Bool,
    currents Bool,
    water_quality Bool,
    dart Bool
)
ENGINE = MergeTree
ORDER BY station
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 21600;
