-- MBTA GTFS schedule archive, facilities.txt: MBTA extension: station facilities - elevators, escalators, parking, bike storage, fare machines. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_facilities UUID '190da64f-531f-5d4f-bf2c-106fb9e752f5'
(
    facility_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    facility_class Nullable(Int32),
    facility_code String,
    facility_desc String,
    facility_lat Nullable(Float64),
    facility_lon Nullable(Float64),
    facility_long_name String,
    facility_short_name String,
    facility_type LowCardinality(String),
    stop_id LowCardinality(String),
    wheelchair_facility Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (facility_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
