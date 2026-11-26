-- MBTA GTFS schedule archive, timeframes.txt: GTFS-Fares v2 time frames. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_timeframes UUID '6f7903aa-3448-56dd-b956-457d16dbb503'
(
    timeframe_group_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    end_time String,
    service_id LowCardinality(String),
    start_time String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (timeframe_group_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
