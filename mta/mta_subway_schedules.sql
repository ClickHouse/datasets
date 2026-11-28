-- MTA subway timetables since 2021: every scheduled stop of every train for each service date, from the working timetables (data.ny.gov, one dataset per year).
ATTACH TABLE datasets.mta_subway_schedules UUID '57dcdeb0-73b0-59cb-b27b-8ea13f0d1ac5'
(
    service_date Date,
    service_code LowCardinality(String),
    train_id String COMMENT 'Working-timetable train id, e.g. ''01 0942+ SFT/242''',
    line LowCardinality(String),
    trip_line LowCardinality(String),
    direction LowCardinality(String) COMMENT 'N or S',
    stop_order UInt16,
    gtfs_stop_id LowCardinality(String) COMMENT 'Joins mta_subway_stations.gtfs_stop_id',
    arrival_time Nullable(DateTime('America/New_York')) COMMENT 'NULL at the origin',
    departure_time Nullable(DateTime('America/New_York')) COMMENT 'NULL at the destination',
    date_difference Int8 COMMENT 'Days between service_date and the calendar date of the stop',
    track LowCardinality(String),
    division LowCardinality(String),
    revenue_service LowCardinality(String),
    timepoint LowCardinality(String),
    trip_type LowCardinality(String),
    path_id LowCardinality(String),
    next_trip_type LowCardinality(String),
    next_trip_time Nullable(DateTime('America/New_York')),
    supplement_schedule_number LowCardinality(String),
    schedule_file_number LowCardinality(String),
    origin_gtfs_stop_id LowCardinality(String),
    destination_gtfs_stop_id LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (service_date, line, train_id, stop_order)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
