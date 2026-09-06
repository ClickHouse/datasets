-- TPC-H table customer (scale factor 10).
ATTACH TABLE datasets.tpch_sf10_customer UUID '0973c664-7b4b-5fc7-bbaf-6cba536f939c'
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
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
