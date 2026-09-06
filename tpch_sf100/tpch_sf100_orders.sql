-- TPC-H table orders (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_orders UUID '5ca79b08-cfd8-5217-95d7-d71b2709173a'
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
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
