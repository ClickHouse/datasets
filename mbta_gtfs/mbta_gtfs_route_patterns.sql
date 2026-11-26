-- MBTA GTFS schedule archive, route_patterns.txt: MBTA extension: the distinct stop sequences each route runs. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_route_patterns UUID '2555fcd0-ffa8-5051-82d1-e01f237093c2'
(
    route_id LowCardinality(String),
    route_pattern_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    canonical_route_pattern Nullable(Int32),
    direction_id Nullable(Int32),
    representative_trip_id String,
    route_pattern_name String,
    route_pattern_sort_order Nullable(Int32),
    route_pattern_time_desc String,
    route_pattern_typicality Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (route_id, route_pattern_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
