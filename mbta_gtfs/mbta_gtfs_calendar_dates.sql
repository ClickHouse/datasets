-- MBTA GTFS schedule archive, calendar_dates.txt: Exceptions to the weekly service patterns: service added or removed on a date. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_calendar_dates UUID 'a4f01e8e-4758-5932-bb93-528ddfdd8cff'
(
    service_id LowCardinality(String),
    date Nullable(Date),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    exception_type Nullable(Int32),
    holiday_name LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (service_id, date, gtfs_active_date)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 3600;
