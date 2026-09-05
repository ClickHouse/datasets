-- TPC-H table region (scale factor 100).
ATTACH TABLE datasets.tpch_region UUID '05191544-6514-5372-b3e6-d6c643876d34'
(
    r_regionkey UInt32,
    r_name FixedString(25),
    r_comment String
)
ENGINE = MergeTree
PRIMARY KEY (r_regionkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
