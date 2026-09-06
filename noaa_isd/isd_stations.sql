-- Per-station climatology derived from the ISD archive: mean temperature, wind speed and pressure.
ATTACH TABLE datasets.isd_stations UUID 'a4f0b33d-0512-5463-8ce8-d15379e8d5f7'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    station String,
    lat Float64,
    lon Float64,
    name String,
    temperature Float32,
    wind_speed Float32,
    pressure Float32,
    obs UInt64
)
ENGINE = MergeTree
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
