-- NOAA GHCNh (Global Historical Climatology Network hourly): hourly surface weather observations of ~39 thousand stations since 1901,
-- the successor of ISD. Values are decoded floats in SI units.
ATTACH TABLE datasets.ghcnh UUID '6954e8b8-1064-55c1-b5f3-268aac65db59'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime64(0),
    lat Float64,
    lon Float64,
    station String,
    name String,
    elevation Nullable(Float32),
    temperature Nullable(Float32) COMMENT 'degC',
    dew_point Nullable(Float32) COMMENT 'degC',
    pressure Nullable(Float32) COMMENT 'hPa, sea level',
    station_pressure Nullable(Float32) COMMENT 'hPa',
    wind_direction Nullable(Int16) COMMENT 'degrees',
    wind_speed Nullable(Float32) COMMENT 'm/s',
    wind_gust Nullable(Float32) COMMENT 'm/s',
    visibility Nullable(Float32) COMMENT 'km',
    ceiling Nullable(Int32) COMMENT 'm',
    cloud_cover Nullable(Float32) COMMENT '%',
    precipitation Nullable(Float32) COMMENT 'mm',
    snow_depth Nullable(Float32) COMMENT 'mm',
    relative_humidity Nullable(Float32) COMMENT '%',
    wet_bulb Nullable(Float32) COMMENT 'degC',
    pressure_tendency Nullable(Float32) COMMENT 'hPa / 3h',
    present_weather String COMMENT 'ww code'
)
ENGINE = ReplacingMergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp, station)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
