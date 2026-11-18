-- Star Schema Benchmark: supplier dimension.
ATTACH TABLE datasets.ssb_sf100_supplier UUID '3e3475e6-a1a0-5708-8ded-f15c9f1a3137'
(
    S_SUPPKEY UInt32,
    S_NAME String,
    S_ADDRESS String,
    S_CITY LowCardinality(String),
    S_NATION LowCardinality(String),
    S_REGION LowCardinality(String),
    S_PHONE String
)
ENGINE = MergeTree
ORDER BY S_SUPPKEY
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
