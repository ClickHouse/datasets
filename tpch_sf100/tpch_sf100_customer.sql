-- TPC-H table customer (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_customer UUID 'c50195d4-4148-530e-9120-1f520daff49b'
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
