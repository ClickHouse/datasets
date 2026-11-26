-- MBTA GTFS schedule archive, trips_properties.txt: MBTA extension: property values of trips. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_trips_properties UUID 'a052f981-3ced-508e-8e5f-9390117e374f'
(
    trip_id String,
    trip_property_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    value LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (trip_id, trip_property_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
