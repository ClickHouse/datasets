-- MBTA GTFS schedule archive, trips.txt: Scheduled trips: route, service pattern, direction, shape. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_trips UUID 'c06f7c2b-726e-5286-970e-278fc10dd643'
(
    route_id LowCardinality(String),
    service_id LowCardinality(String),
    trip_id String,
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    bikes_allowed Nullable(Int32),
    block_id LowCardinality(String),
    direction_id Nullable(Int32),
    route_pattern_id LowCardinality(String),
    shape_id LowCardinality(String),
    trip_headsign LowCardinality(String),
    trip_route_type Nullable(Int32),
    trip_short_name String,
    wheelchair_accessible Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (route_id, service_id, trip_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
