-- MTA bus route segment speeds since 2023: average travel time and speed between consecutive timepoints per route, direction, day of week and hour, per month (data.ny.gov 58t6-89vi, kufs-yh3x).
ATTACH TABLE datasets.mta_bus_segment_speeds UUID 'c1922542-3634-56e0-b4fa-1214888969e0'
(
    year UInt16,
    month UInt8,
    timestamp DateTime('America/New_York') COMMENT 'Representative hour of the month for this day of week and hour',
    day_of_week LowCardinality(String),
    hour_of_day UInt8,
    route_id LowCardinality(String),
    direction LowCardinality(String),
    borough LowCardinality(String),
    route_type LowCardinality(String),
    stop_order UInt16,
    timepoint_stop_id UInt32,
    timepoint_stop_name LowCardinality(String),
    timepoint_stop_latitude Nullable(Float64),
    timepoint_stop_longitude Nullable(Float64),
    next_timepoint_stop_id UInt32,
    next_timepoint_stop_name LowCardinality(String),
    next_timepoint_stop_latitude Nullable(Float64),
    next_timepoint_stop_longitude Nullable(Float64),
    road_distance Float64 COMMENT 'Miles',
    average_travel_time Float64 COMMENT 'Minutes',
    average_road_speed Float64 COMMENT 'Miles per hour',
    bus_trip_count UInt32
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(timestamp), route_id, direction, stop_order, timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
