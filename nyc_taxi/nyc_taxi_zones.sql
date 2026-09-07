-- TLC taxi zone lookup: the 265 zones referenced by pu_location_id / do_location_id.
ATTACH TABLE datasets.nyc_taxi_zones UUID 'd0bac362-b5ce-55b5-a718-a4ac00818538'
(
    location_id UInt16,
    borough LowCardinality(String),
    zone String,
    service_zone LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY location_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
