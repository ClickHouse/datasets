-- MBTA GTFS schedule archive, stop_times.txt: Scheduled arrival and departure of every trip at every stop. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_stop_times UUID 'bb5a755d-f54d-58d1-9197-7d46375f66dc'
(
    trip_id String,
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    stop_sequence Nullable(Int32),
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    arrival_time String,
    checkpoint_id LowCardinality(String),
    continuous_drop_off Nullable(Int32),
    continuous_pickup Nullable(Int32),
    departure_time String,
    drop_off_type Nullable(Int32),
    pickup_type Nullable(Int32),
    stop_headsign LowCardinality(String),
    stop_id LowCardinality(String),
    timepoint Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (trip_id, gtfs_active_date, stop_sequence)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 3600;
