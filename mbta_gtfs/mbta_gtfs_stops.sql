-- MBTA GTFS schedule archive, stops.txt: Stops, platforms, stations and entrances. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_stops UUID '3d735327-509a-56cb-bc5e-13132fa2d7a3'
(
    stop_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    at_street String,
    level_id LowCardinality(String),
    location_type Nullable(Int32),
    municipality LowCardinality(String),
    on_street String,
    parent_station LowCardinality(String),
    platform_code LowCardinality(String),
    platform_name LowCardinality(String),
    stop_address String,
    stop_code String,
    stop_desc String,
    stop_lat Nullable(Float64),
    stop_lon Nullable(Float64),
    stop_name String,
    stop_url String,
    vehicle_type Nullable(Int32),
    wheelchair_boarding Nullable(Int32),
    zone_id LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (stop_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
