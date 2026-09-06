-- Join Order Benchmark (IMDb snapshot) table complete_cast.
ATTACH TABLE datasets.job_complete_cast UUID 'e47e3138-1e32-5253-b1ad-6a46f7133095'
(
    id Int32,
    movie_id Nullable(Int32),
    subject_id Int32,
    status_id Int32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
