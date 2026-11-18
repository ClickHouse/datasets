-- TPC-H table region (scale factor 100).
ATTACH TABLE datasets.tpch_sf1000_region UUID '4938de7c-4846-5a03-8738-cd777880179d'
(
    r_regionkey UInt32,
    r_name FixedString(25),
    r_comment String
)
ENGINE = MergeTree
PRIMARY KEY (r_regionkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
