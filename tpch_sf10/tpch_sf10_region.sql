-- TPC-H table region (scale factor 10).
ATTACH TABLE datasets.tpch_sf10_region UUID 'bd0d5940-68df-51f5-896b-03e0a6cbaf0d'
(
    r_regionkey UInt32,
    r_name FixedString(25),
    r_comment String
)
ENGINE = MergeTree
PRIMARY KEY (r_regionkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
