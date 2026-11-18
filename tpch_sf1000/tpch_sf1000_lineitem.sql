-- TPC-H table lineitem (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_lineitem UUID 'a4546c16-f0a7-58f3-ad23-2c9388f439a4'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
