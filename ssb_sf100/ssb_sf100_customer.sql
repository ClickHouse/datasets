-- Star Schema Benchmark: customer dimension.
ATTACH TABLE datasets.ssb_sf100_customer UUID '7956fa15-029f-511b-824d-4206089da692'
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
