-- Star Schema Benchmark: supplier dimension.
ATTACH TABLE datasets.ssb_supplier UUID 'dd07c855-e32e-5c52-bc86-b43c911d6ef2'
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
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
