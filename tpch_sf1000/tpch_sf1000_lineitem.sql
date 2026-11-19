-- o_orderkey/l_orderkey must be 64-bit at this scale: TPC-H allocates order keys sparsely
-- up to 6,000,000,000 for 1,500,000,000 orders, which overflows UInt32 (4,294,967,295).
-- DuckDB emits them as Parquet int64 and ClickHouse narrows them silently on insert, so the
-- damage shows up only as impossible values - a min of 0 and 2^30 distinct keys where there
-- should be 1.5 billion. Caught by the monitor's orders/lineitem agreement check, 2026-11-19.
-- TPC-H table lineitem (scale factor 1000).
ATTACH TABLE datasets.tpch_sf1000_lineitem UUID 'a4546c16-f0a7-58f3-ad23-2c9388f439a4'
(
    l_orderkey UInt64,
    l_partkey UInt32,
    l_suppkey UInt32,
    l_linenumber Int32,
    l_quantity Decimal(12,
    2),
    l_extendedprice Decimal(12,
    2),
    l_discount Decimal(12,
    2),
    l_tax Decimal(12,
    2),
    l_returnflag FixedString(1),
    l_linestatus FixedString(1),
    l_shipdate Date,
    l_commitdate Date,
    l_receiptdate Date,
    l_shipinstruct FixedString(25),
    l_shipmode FixedString(10),
    l_comment String
)
ENGINE = MergeTree
PRIMARY KEY (l_orderkey, l_linenumber)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
