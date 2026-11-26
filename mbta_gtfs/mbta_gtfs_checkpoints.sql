-- MBTA GTFS schedule archive, checkpoints.txt: MBTA extension: timing checkpoints referenced by stop_times.checkpoint_id. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_checkpoints UUID '7a2f2c42-2da7-5237-bcb7-4c40320d7ce9'
(
    checkpoint_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    checkpoint_name String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (checkpoint_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
