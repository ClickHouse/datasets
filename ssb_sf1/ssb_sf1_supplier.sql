-- Star Schema Benchmark: supplier dimension.
ATTACH TABLE datasets.ssb_sf1_supplier UUID '1c51baff-a143-55a5-8f3e-a6ad807bd22f'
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
