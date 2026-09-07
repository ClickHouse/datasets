-- NASA FIRMS active fire detections (VIIRS S-NPP, 375 m): every satellite fire / thermal anomaly detection with fire radiative power.
ATTACH TABLE datasets.firms UUID '8c4b42e7-831b-55ce-875f-4765c40ca377'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime,
    acq_date Date,
    lat Float64,
    lon Float64,
    brightness Float32 COMMENT 'bright_ti4, Kelvin',
    frp Float32 COMMENT 'fire radiative power, MW',
    confidence LowCardinality(String) COMMENT 'l / n / h',
    daynight LowCardinality(String),
    satellite LowCardinality(String),
    country LowCardinality(String)
)
ENGINE = ReplacingMergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp, satellite)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 21600;
