-- TPC-H table nation (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_nation UUID '68756609-87b6-51e7-a6bd-a3bfbc31a8e6'
(
    n_nationkey UInt32,
    n_name FixedString(25),
    n_regionkey UInt32,
    n_comment String
)
ENGINE = MergeTree
PRIMARY KEY (n_nationkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
