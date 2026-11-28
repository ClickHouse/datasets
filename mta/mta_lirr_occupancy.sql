-- LIRR stop-level train occupancy since 2024: passengers aboard each car of each train departing each stop, from the car load-weigh sensors (data.ny.gov hb2b-cimm).
ATTACH TABLE datasets.mta_lirr_occupancy UUID 'f74d8852-da0e-582c-a9c3-3ad571a9a25e'
(
    unique_trip UInt64,
    service_date Date,
    trip_id String,
    trip_id_numeric Nullable(UInt32),
    direction UInt8,
    stop_code LowCardinality(String),
    stop_name LowCardinality(String),
    stop_order UInt16,
    passengers_by_car Array(Nullable(UInt16)) COMMENT 'Estimated passengers in each car, front to back; NULL where the car reported no load; empty for some trains with missing_load_data',
    total_passengers Nullable(UInt32) COMMENT 'NULL when missing_load_data',
    train_occupancy Nullable(Float64) COMMENT 'total_passengers / train_capacity; NULL when missing_load_data',
    car_count UInt8,
    car_capacities Array(Nullable(UInt16)) COMMENT 'Seats in each car',
    train_capacity UInt32,
    scheduled_time DateTime('America/New_York') COMMENT 'Scheduled departure from this stop',
    model LowCardinality(String) COMMENT 'Rolling stock, e.g. M7',
    missing_load_data UInt8,
    trip_origin_station LowCardinality(String),
    trip_destination_station LowCardinality(String),
    trip_origin_station_name LowCardinality(String),
    trip_destination_station_name LowCardinality(String) COMMENT 'Called trip_destination_station_1 at the source',
    branch_id LowCardinality(String),
    branch_name LowCardinality(String),
    pattern_name LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (service_date, trip_id, stop_order)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
