-- MBTA GTFS schedule archive, areas.txt: Fare areas. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_areas UUID 'f93853a6-b3ba-5bba-b364-3a7bb114d679'
(
    area_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    area_name String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (area_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
