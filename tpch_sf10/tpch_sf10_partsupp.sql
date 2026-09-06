-- TPC-H table partsupp (scale factor 10).
ATTACH TABLE datasets.tpch_sf10_partsupp UUID '73a19283-b3ed-5419-8f4e-c107f66fc518'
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
