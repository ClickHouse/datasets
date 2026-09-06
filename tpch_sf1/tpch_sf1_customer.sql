-- TPC-H table customer (scale factor 1).
ATTACH TABLE datasets.tpch_sf1_customer UUID 'e2b9f6b7-31ca-5400-88da-703790920e44'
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
