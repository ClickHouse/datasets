-- TPC-H table part (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_part UUID 'c3a5bc6f-0eba-57a2-9c4f-f5fad9f24258'
(
    p_partkey UInt32,
    p_name String,
    p_mfgr FixedString(25),
    p_brand FixedString(10),
    p_type String,
    p_size Int32,
    p_container FixedString(10),
    p_retailprice Decimal(12,
    2),
    p_comment String
)
ENGINE = MergeTree
PRIMARY KEY (p_partkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
