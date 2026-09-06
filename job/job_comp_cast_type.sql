-- Join Order Benchmark (IMDb snapshot) table comp_cast_type.
ATTACH TABLE datasets.job_comp_cast_type UUID 'c9f00560-7933-5445-b8dc-4aefc700dec5'
(
    id Int32,
    kind String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
