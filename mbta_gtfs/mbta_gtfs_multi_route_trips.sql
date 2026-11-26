-- MBTA GTFS schedule archive, multi_route_trips.txt: MBTA extension: trips that also serve additional routes. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_multi_route_trips UUID '09bb1c3e-29b2-5982-98b0-c5e9eeb0bf34'
(
    trip_id String,
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    added_route_id LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (trip_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
