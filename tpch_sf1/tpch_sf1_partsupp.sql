-- TPC-H table partsupp (scale factor 1).
ATTACH TABLE datasets.tpch_sf1_partsupp UUID '680cd2e1-7dcd-5869-a445-2e8910df1106'
(
    ps_partkey UInt32,
    ps_suppkey UInt32,
    ps_availqty Int32,
    ps_supplycost Decimal(12,
    2),
    ps_comment String
)
ENGINE = MergeTree
PRIMARY KEY (ps_partkey, ps_suppkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
