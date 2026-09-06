-- TPC-H table nation (scale factor 10).
ATTACH TABLE datasets.tpch_sf10_nation UUID '45870fbd-04c1-5d84-988b-7b223c560c75'
(
    n_nationkey UInt32,
    n_name FixedString(25),
    n_regionkey UInt32,
    n_comment String
)
ENGINE = MergeTree
PRIMARY KEY (n_nationkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
