-- TPC-H table nation (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_nation UUID '55b216b0-9f2f-5a38-bfa9-4ae9c5add9c4'
(
    n_nationkey UInt32,
    n_name FixedString(25),
    n_regionkey UInt32,
    n_comment String
)
ENGINE = MergeTree
PRIMARY KEY (n_nationkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
