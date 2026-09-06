-- Coffee shop benchmark: the 1000 shop locations.
ATTACH TABLE datasets.coffeeshop_dim_locations UUID '7e33bec1-3b26-57ab-bc5c-99e91851db81'
(
    record_id String,
    location_id String,
    city LowCardinality(String),
    state LowCardinality(String),
    country LowCardinality(String),
    region LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY location_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
