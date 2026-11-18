-- TPC-H table orders (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_orders UUID 'fc455b87-bffe-5145-93a1-aef024e7476f'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
