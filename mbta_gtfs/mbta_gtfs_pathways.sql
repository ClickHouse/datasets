-- MBTA GTFS schedule archive, pathways.txt: Walkways, stairs, escalators and elevators inside stations. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_pathways UUID '47a52628-dd05-5824-bbad-3932efba11a0'
(
    pathway_id String,
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    facility_id Nullable(Int32),
    from_stop_id LowCardinality(String),
    instructions String,
    is_bidirectional Nullable(Int32),
    length Nullable(Float64),
    max_slope Nullable(Float64),
    pathway_code Nullable(Float64),
    pathway_mode Nullable(Int32),
    pathway_name String,
    signposted_as String,
    stair_count Nullable(Int32),
    to_stop_id LowCardinality(String),
    traversal_time Nullable(Int32),
    wheelchair_length Nullable(Float64),
    wheelchair_traversal_time Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (pathway_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
