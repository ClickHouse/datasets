-- Ship positions (AIS) in US coastal waters from NOAA MarineCadastre, one row per received AIS message, since 2018.
ATTACH TABLE datasets.ais_positions UUID 'ea9e4d10-8648-5131-a90a-3ee4ac7456b3'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime,
    lat Float64,
    lon Float64,
    mmsi UInt32,
    sog Float32 COMMENT 'speed over ground, knots',
    cog Float32 COMMENT 'course over ground, degrees',
    heading UInt16,
    nav_status UInt8,
    vessel_name LowCardinality(String),
    imo String,
    call_sign String,
    vessel_type UInt16,
    length Float32,
    width Float32,
    draft Float32,
    cargo UInt16,
    transceiver_class FixedString(1)
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
