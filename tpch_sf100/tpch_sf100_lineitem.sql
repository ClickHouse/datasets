-- TPC-H table lineitem (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_lineitem UUID 'ab20b4f9-7f40-5a95-bae8-e1ed7359158c'
(
    l_orderkey UInt32,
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
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
