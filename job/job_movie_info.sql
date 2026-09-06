-- Join Order Benchmark (IMDb snapshot) table movie_info.
ATTACH TABLE datasets.job_movie_info UUID '2ae3a9f3-f9d2-5c0d-9276-0adc3cf67ad6'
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
