-- TPC-H table customer (scale factor 100).
ATTACH TABLE datasets.tpch_customer UUID '38534c6b-dc36-5fea-9366-dca772735a86'
(
    c_custkey UInt32,
    c_name String,
    c_address String,
    c_nationkey UInt32,
    c_phone FixedString(15),
    c_acctbal Decimal(12,
    2),
    c_mktsegment FixedString(10),
    c_comment String
)
ENGINE = MergeTree
PRIMARY KEY (c_custkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
