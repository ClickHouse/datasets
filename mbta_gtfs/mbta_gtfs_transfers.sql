-- MBTA GTFS schedule archive, transfers.txt: Transfer rules between stops and trips. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_transfers UUID '8b5f4db7-39ce-5231-b6df-0eadbc37e24d'
(
    from_stop_id LowCardinality(String),
    to_stop_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    from_trip_id String,
    min_transfer_time Nullable(Int32),
    min_walk_time Nullable(Int32),
    min_wheelchair_time Nullable(Int32),
    suggested_buffer_time Nullable(Int32),
    to_trip_id String,
    transfer_type Nullable(Int32),
    wheelchair_transfer Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (from_stop_id, to_stop_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
