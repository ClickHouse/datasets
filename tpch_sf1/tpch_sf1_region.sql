-- TPC-H table region (scale factor 1).
ATTACH TABLE datasets.tpch_sf1_region UUID '7f1b273e-4e34-58c3-8b0b-7cdabd3f5738'
(
    r_regionkey UInt32,
    r_name FixedString(25),
    r_comment String
)
ENGINE = MergeTree
PRIMARY KEY (r_regionkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
