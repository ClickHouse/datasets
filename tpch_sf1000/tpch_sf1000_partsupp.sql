-- TPC-H table partsupp (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_partsupp UUID 'dfef6704-7660-55a9-81ff-453a5ce5f0dc'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
