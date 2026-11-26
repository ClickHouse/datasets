-- MBTA GTFS schedule archive, fare_media.txt: GTFS-Fares v2 fare media (CharlieCard, cash, ...). Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_fare_media UUID '8bc2bcc8-694e-5955-be1d-1782b902c1be'
(
    fare_media_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    fare_media_name String,
    fare_media_type Nullable(Int32),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (fare_media_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
