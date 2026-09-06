-- TPC-H table supplier (scale factor 1).
ATTACH TABLE datasets.tpch_sf1_supplier UUID '5d839eb7-bc0e-5150-b5cc-48656a28d2cd'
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
