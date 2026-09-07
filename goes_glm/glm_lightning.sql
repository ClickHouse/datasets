-- Lightning flashes over the Americas from the Geostationary Lightning Mapper on NOAA GOES-East (GOES-16 until April 2025, GOES-19 since).
ATTACH TABLE datasets.glm_lightning UUID '9cc1c4aa-496d-510c-96fb-3ce389b44d60'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime,
    lat Float64,
    lon Float64,
    energy Float32 COMMENT 'radiant energy, J',
    area Float32 COMMENT 'flash footprint, m^2'
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 300;
