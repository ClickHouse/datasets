-- Star Schema Benchmark: part dimension.
ATTACH TABLE datasets.ssb_sf10_part UUID 'ab21b1ab-6e73-5d0f-bb2a-4dceb84fbca5'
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
