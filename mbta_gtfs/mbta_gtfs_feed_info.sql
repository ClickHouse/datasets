-- MBTA GTFS schedule archive, feed_info.txt: One row per published schedule version (feed_version), with the dates it was in effect. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_feed_info UUID '3b5d6c4f-d6ee-5825-8cc4-67ae537df1c2'
(
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    feed_contact_email LowCardinality(String),
    feed_end_date Nullable(Date),
    feed_id LowCardinality(String),
    feed_lang LowCardinality(String),
    feed_publisher_name LowCardinality(String),
    feed_publisher_url LowCardinality(String),
    feed_start_date Nullable(Date),
    feed_version String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
