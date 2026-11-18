-- Star Schema Benchmark: supplier dimension.
ATTACH TABLE datasets.ssb_sf1000_supplier UUID '3d6f4df1-16e8-52c5-b09b-d4266a1c04d0'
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
