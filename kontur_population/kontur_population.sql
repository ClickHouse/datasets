-- Kontur Population: world population density on H3 hexagons (resolution 8, about 460 m), 33 million cells, each at its centroid.
ATTACH TABLE datasets.kontur_population UUID '1b193882-548e-5cfd-82b7-4f0bafaf2525'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    lat Float64,
    lon Float64,
    population Float32,
    h3 String,
    h3_index UInt64 MATERIALIZED reinterpretAsUInt64(reverse(unhex(h3)))
)
ENGINE = MergeTree
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
