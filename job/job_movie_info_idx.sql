-- Join Order Benchmark (IMDb snapshot) table movie_info_idx.
ATTACH TABLE datasets.job_movie_info_idx UUID '081574be-1040-5660-9052-ff88c8bb1524'
(
    id Int32,
    movie_id Int32,
    info_type_id Int32,
    info String,
    note Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
