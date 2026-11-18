-- TPC-H table part (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_part UUID '161bbe2c-b6c9-5686-8689-f1b4e7ff0b50'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
