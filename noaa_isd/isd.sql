-- NOAA ISD (Integrated Surface Database) archive, 1901-2025: hourly surface weather observations, decoded from the packed ISD code fields.
ATTACH TABLE datasets.isd UUID '332aa46a-404f-5e19-b1f6-90bc761b5232'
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
    report_type LowCardinality(String),
    call_sign String,
    quality_control LowCardinality(String),
    wind_direction Nullable(Int16),
    wind_speed Nullable(Float32),
    wind_gust Nullable(Float32),
    temperature Nullable(Float32),
    dew_point Nullable(Float32),
    pressure Nullable(Float32),
    station_pressure Nullable(Float32),
    visibility Nullable(Float32),
    ceiling Nullable(Int32),
    cloud_cover Nullable(Float32),
    cloud_base Nullable(Int32),
    precipitation Nullable(Float32),
    snow_depth Nullable(Float32),
    sea_surface_temp Nullable(Float32),
    present_weather Nullable(Int16),
    pressure_tendency Nullable(Float32)
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
