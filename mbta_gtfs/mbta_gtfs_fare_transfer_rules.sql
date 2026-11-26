-- MBTA GTFS schedule archive, fare_transfer_rules.txt: GTFS-Fares v2 transfer rules. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_fare_transfer_rules UUID '59c9d9b0-4138-53f4-b67b-34d0bfebd4c0'
(
    from_leg_group_id LowCardinality(String),
    to_leg_group_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    duration_limit Nullable(Int32),
    duration_limit_type Nullable(Int32),
    fare_product_id LowCardinality(String),
    fare_transfer_type Nullable(Int32),
    transfer_count Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (from_leg_group_id, to_leg_group_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
