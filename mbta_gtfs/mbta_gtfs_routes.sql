-- MBTA GTFS schedule archive, routes.txt: Routes: bus, subway, light rail, commuter rail, ferry. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_routes UUID '6fa57d56-acdf-5175-af93-f445c65ada88'
(
    route_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    agency_id Nullable(Int32),
    line_id LowCardinality(String),
    listed_route Nullable(Int32),
    network_id LowCardinality(String),
    route_color LowCardinality(String),
    route_desc String,
    route_fare_class LowCardinality(String),
    route_long_name String,
    route_short_name String,
    route_sort_order Nullable(Int32),
    route_text_color LowCardinality(String),
    route_type Nullable(Int32),
    route_url String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (route_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
