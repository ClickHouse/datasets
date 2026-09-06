-- TPC-H table partsupp (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_partsupp UUID '7a48550e-8813-58df-972e-225c57a9ae25'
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
