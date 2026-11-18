-- Star Schema Benchmark: supplier dimension.
ATTACH TABLE datasets.ssb_sf10_supplier UUID '524d95c4-824a-56d1-a75e-4e7ff7fb5fa2'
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
