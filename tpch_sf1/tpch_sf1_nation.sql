-- TPC-H table nation (scale factor 1).
ATTACH TABLE datasets.tpch_sf1_nation UUID '8e61670e-ec4a-5172-9078-d71b886f23f9'
(
    n_nationkey UInt32,
    n_name FixedString(25),
    n_regionkey UInt32,
    n_comment String
)
ENGINE = MergeTree
PRIMARY KEY (n_nationkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
