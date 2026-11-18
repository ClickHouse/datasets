-- TPC-H table customer (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_customer UUID '10d55afc-6968-58ef-aae0-a9cc1ed5aa07'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
