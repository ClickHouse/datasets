-- MBTA GTFS schedule archive, trips_properties_definitions.txt: MBTA extension: what each trip property means. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_trips_properties_definitions UUID '2733f83b-8b02-5f5e-ba41-94acb48d042a'
(
    trip_property_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    definition LowCardinality(String),
    possible_values LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (trip_property_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
