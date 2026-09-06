-- Live public-transit vehicle positions from GTFS-Realtime feeds (default: MBTA Boston), polled every 15 seconds.
ATTACH TABLE datasets.gtfs_vehicle_positions UUID '18332f41-a2fa-52eb-909d-1e93766cdf99'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime,
    lat Float64,
    lon Float64,
    feed LowCardinality(String),
    vehicle_id String,
    route_id LowCardinality(String),
    trip_id String,
    bearing Float32,
    speed Float32
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
