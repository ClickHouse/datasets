-- Join Order Benchmark (IMDb snapshot) table role_type.
ATTACH TABLE datasets.job_role_type UUID '934770d6-8e85-5d39-ab59-31cb6e3747ec'
(
    id Int32,
    role String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
