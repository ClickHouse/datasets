-- MTA bus stop ridership estimates since 2024: modelled average boardings per stop, route, direction, day of week and hour, per month (data.ny.gov fvdm-uavx).
ATTACH TABLE datasets.mta_bus_stop_ridership UUID 'ab4c0fb2-4d8b-531d-b7e8-dd17114ae9a3'
(
    month Date,
    weekday LowCardinality(String),
    day_type LowCardinality(String) COMMENT 'weekday or weekend',
    hour UInt8,
    route_id LowCardinality(String),
    trip_type LowCardinality(String),
    stop_id LowCardinality(String) COMMENT 'Joins mta_bus_stops.stop_id',
    direction_id UInt8,
    stop_sequence Nullable(UInt16),
    estimated_ridership Nullable(Float64) COMMENT 'NULL where the MTA suppressed the estimate'
)
ENGINE = MergeTree
ORDER BY (month, route_id, stop_id, hour)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
