-- MBTA GTFS schedule archive, fare_products.txt: GTFS-Fares v2 fare products and prices. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_fare_products UUID 'e8697dab-e204-53f2-b03a-32cd62a7ae99'
(
    fare_product_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    amount Nullable(Float64),
    currency LowCardinality(String),
    fare_media_id LowCardinality(String),
    fare_product_name String,
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (fare_product_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
