-- Star Schema Benchmark: part dimension.
ATTACH TABLE datasets.ssb_sf1000_part UUID 'c0a0a49a-8fba-52b8-9924-87e7ee0cbd4e'
(
    P_PARTKEY UInt32,
    P_NAME String,
    P_MFGR LowCardinality(String),
    P_CATEGORY LowCardinality(String),
    P_BRAND LowCardinality(String),
    P_COLOR LowCardinality(String),
    P_TYPE LowCardinality(String),
    P_SIZE UInt8,
    P_CONTAINER LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY P_PARTKEY
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
