-- TPC-H table region (scale factor 100).
ATTACH TABLE datasets.tpch_sf100_region UUID '209c7d19-2683-5e02-9a9e-c5ce9d188b67'
(
    r_regionkey UInt32,
    r_name FixedString(25),
    r_comment String
)
ENGINE = MergeTree
PRIMARY KEY (r_regionkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
