-- TPC-H table supplier (scale factor 10).
ATTACH TABLE datasets.tpch_sf10_supplier UUID '4edbc125-9bbc-5e1e-bf7e-cfb77964d9cf'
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
