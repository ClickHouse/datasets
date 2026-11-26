-- MBTA GTFS schedule archive, directions.txt: MBTA extension: the name and destination of each direction of a route. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_directions UUID '83c1ea3d-b6e4-5983-815d-582c218caa8c'
(
    route_id LowCardinality(String),
    direction_id Nullable(Int32),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    direction LowCardinality(String),
    direction_destination LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (route_id, direction_id, gtfs_active_date)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 3600;
