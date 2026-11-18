-- TPC-H table supplier (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_supplier UUID '85688270-bfaa-5f40-a29e-06d08637e69d'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
