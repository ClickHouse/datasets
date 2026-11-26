-- MBTA GTFS schedule archive, linked_datasets.txt: MBTA extension: the GTFS-Realtime feeds published alongside the schedule. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_linked_datasets UUID 'd1d9802b-0680-5fbb-9d7b-208592724793'
(
    url String,
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    authentication_type Nullable(Int32),
    service_alerts Nullable(Int32),
    trip_updates Nullable(Int32),
    vehicle_positions Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (url, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
