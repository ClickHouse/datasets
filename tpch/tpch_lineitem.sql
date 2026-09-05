-- TPC-H table lineitem (scale factor 100).
ATTACH TABLE datasets.tpch_lineitem UUID 'c84858ad-fe43-5dfd-b8f1-63f76b8d3da0'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
