-- Join Order Benchmark (IMDb snapshot) table cast_info.
ATTACH TABLE datasets.job_cast_info UUID '1eee0e66-65ed-5fb8-87e5-9cb6669ddb83'
(
    id Int32,
    person_id Int32,
    movie_id Int32,
    person_role_id Nullable(Int32),
    note Nullable(String),
    nr_order Nullable(Int32),
    role_id Int32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
