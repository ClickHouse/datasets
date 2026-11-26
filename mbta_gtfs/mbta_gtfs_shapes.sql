-- MBTA GTFS schedule archive, shapes.txt: Points of the geographic path of each shape_id. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_shapes UUID '6d42377b-8fb4-5b56-8266-3698284dc0a3'
(
    shape_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    shape_pt_sequence Nullable(Int32),
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    shape_dist_traveled Nullable(Float64),
    shape_pt_lat Nullable(Float64),
    shape_pt_lon Nullable(Float64),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (shape_id, gtfs_active_date, shape_pt_sequence)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 3600;
