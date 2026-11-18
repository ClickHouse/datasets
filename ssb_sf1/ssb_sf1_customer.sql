-- Star Schema Benchmark: customer dimension.
ATTACH TABLE datasets.ssb_sf1_customer UUID '4c628b95-a7d1-5a2b-83cf-5ac557c42ea4'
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
