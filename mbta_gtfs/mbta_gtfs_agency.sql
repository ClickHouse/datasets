-- MBTA GTFS schedule archive, agency.txt: Transit agencies in the feed. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_agency UUID '0c532ffa-0abd-5aab-845c-5ce6a210fe19'
(
    agency_id Nullable(Int32),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    agency_lang LowCardinality(String),
    agency_name LowCardinality(String),
    agency_phone LowCardinality(String),
    agency_timezone LowCardinality(String),
    agency_url LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (agency_id, gtfs_active_date)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 3600;
