-- MBTA GTFS schedule archive, levels.txt: Station levels. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_levels UUID 'd1d1ac8f-1246-5a74-ad8a-d12528fd74cc'
(
    level_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    level_elevation String,
    level_index Nullable(Float64),
    level_name String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (level_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
