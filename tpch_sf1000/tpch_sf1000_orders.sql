-- o_orderkey/l_orderkey must be 64-bit at this scale: TPC-H allocates order keys sparsely
-- up to 6,000,000,000 for 1,500,000,000 orders, which overflows UInt32 (4,294,967,295).
-- DuckDB emits them as Parquet int64 and ClickHouse narrows them silently on insert, so the
-- damage shows up only as impossible values - a min of 0 and 2^30 distinct keys where there
-- should be 1.5 billion. Caught by the monitor's orders/lineitem agreement check, 2026-11-19.
-- TPC-H table orders (scale factor 1000).
ATTACH TABLE datasets.tpch_sf1000_orders UUID 'fc455b87-bffe-5145-93a1-aef024e7476f'
(
    o_orderkey UInt64,
    o_custkey UInt32,
    o_orderstatus FixedString(1),
    o_totalprice Decimal(12,
    2),
    o_orderdate Date,
    o_orderpriority FixedString(15),
    o_clerk FixedString(15),
    o_shippriority Int32,
    o_comment String
)
ENGINE = MergeTree
PRIMARY KEY (o_orderkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
