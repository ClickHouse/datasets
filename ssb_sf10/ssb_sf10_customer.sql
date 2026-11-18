-- Star Schema Benchmark: customer dimension.
ATTACH TABLE datasets.ssb_sf10_customer UUID 'fad3e752-1916-546c-9ce9-0caaa4ab2c00'
(
    C_CUSTKEY UInt32,
    C_NAME String,
    C_ADDRESS String,
    C_CITY LowCardinality(String),
    C_NATION LowCardinality(String),
    C_REGION LowCardinality(String),
    C_PHONE String,
    C_MKTSEGMENT LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY C_CUSTKEY
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
