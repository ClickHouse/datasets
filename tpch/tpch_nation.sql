-- TPC-H table nation (scale factor 100).
ATTACH TABLE datasets.tpch_nation UUID 'f6e69b37-ad23-587d-8297-a0ee9095744e'
(
    n_nationkey UInt32,
    n_name FixedString(25),
    n_regionkey UInt32,
    n_comment String
)
ENGINE = MergeTree
PRIMARY KEY (n_nationkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
