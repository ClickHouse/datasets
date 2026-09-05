-- TPC-H table orders (scale factor 100).
ATTACH TABLE datasets.tpch_orders UUID '35e5cbfd-f8e9-5e7e-8fa6-9344fb90c6f9'
(
    o_orderkey UInt32,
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
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
