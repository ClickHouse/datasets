-- Live public-transit vehicle positions from GTFS-Realtime feeds (default: MBTA Boston), polled every 15 seconds; one row per new vehicle report.
ATTACH TABLE datasets.gtfs_vehicle_positions UUID '18332f41-a2fa-52eb-909d-1e93766cdf99'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime COMMENT 'When the vehicle reported this position (VehiclePosition.timestamp; the poll time if the feed omits it)',
    lat Float64,
    lon Float64,
    feed LowCardinality(String) COMMENT 'Name of the feed in GTFS_FEEDS, e.g. MBTA',
    vehicle_id String,
    vehicle_label String COMMENT 'User-visible label, e.g. the number painted on the bus',
    route_id LowCardinality(String),
    trip_id String,
    direction_id Nullable(UInt8),
    start_date Nullable(Date) COMMENT 'Service date of the trip',
    start_time String COMMENT 'Scheduled start of the trip, HH:MM:SS; may exceed 24:00:00 for trips past midnight',
    schedule_relationship LowCardinality(String) COMMENT 'SCHEDULED, ADDED, UNSCHEDULED, CANCELED, ...',
    stop_id LowCardinality(String) COMMENT 'The stop the vehicle is at or heading to',
    current_stop_sequence Nullable(UInt32),
    current_status LowCardinality(String) COMMENT 'INCOMING_AT, STOPPED_AT or IN_TRANSIT_TO',
    occupancy_status LowCardinality(String),
    occupancy_percentage Nullable(UInt16),
    bearing Nullable(Float32) COMMENT 'Degrees clockwise from true north; NULL when not reported',
    speed Nullable(Float32) COMMENT 'Metres per second; NULL when not reported (most MBTA buses do not report it)'
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
