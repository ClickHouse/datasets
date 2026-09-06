-- TPC-H table part (scale factor 10).
ATTACH TABLE datasets.tpch_sf10_part UUID '3afb8c19-356f-5c9c-bd81-ec9f0136cd0b'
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
