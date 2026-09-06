-- TPC-H table supplier (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_supplier UUID '0ddb5dba-ab32-50b2-95e2-0dd8cb96fc03'
(
    s_suppkey UInt32,
    s_name FixedString(25),
    s_address String,
    s_nationkey UInt32,
    s_phone FixedString(15),
    s_acctbal Decimal(12,
    2),
    s_comment String
)
ENGINE = MergeTree
PRIMARY KEY (s_suppkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
