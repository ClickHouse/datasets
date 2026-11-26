-- MBTA GTFS schedule archive, calendar_attributes.txt: MBTA extension: descriptions and schedule types of each service_id. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_calendar_attributes UUID 'f208ee88-dc28-53dd-9d05-63d778a6e599'
(
    service_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    rating_description LowCardinality(String),
    rating_end_date Nullable(Date),
    rating_start_date Nullable(Date),
    service_description LowCardinality(String),
    service_schedule_name LowCardinality(String),
    service_schedule_type LowCardinality(String),
    service_schedule_typicality Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (service_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
