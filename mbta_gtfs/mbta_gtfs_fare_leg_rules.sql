-- MBTA GTFS schedule archive, fare_leg_rules.txt: GTFS-Fares v2 fare leg rules. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_fare_leg_rules UUID '16faa788-6749-5872-8755-f4d2fde4141a'
(
    fare_product_id LowCardinality(String),
    leg_group_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    from_area_id LowCardinality(String),
    from_timeframe_group_id LowCardinality(String),
    network_id LowCardinality(String),
    to_area_id LowCardinality(String),
    to_timeframe_group_id LowCardinality(String),
    transfer_only Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (fare_product_id, leg_group_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
