-- TPC-H table partsupp (scale factor 100).
ATTACH TABLE datasets.tpch_partsupp UUID 'ed3cd246-2258-5aee-82b4-6a92583bad58'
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
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
