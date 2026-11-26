-- MBTA GTFS schedule archive, calendar.txt: Weekly service patterns per service_id, with their date ranges. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_calendar UUID '68f5ce9e-7604-5339-a24a-ccb9a9573bf5'
(
    service_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    end_date Nullable(Date),
    friday Nullable(Int32),
    monday Nullable(Int32),
    saturday Nullable(Int32),
    start_date Nullable(Date),
    sunday Nullable(Int32),
    thursday Nullable(Int32),
    tuesday Nullable(Int32),
    wednesday Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (service_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
