-- Join Order Benchmark (IMDb snapshot) table movie_companies.
ATTACH TABLE datasets.job_movie_companies UUID 'cf89d060-8dc1-5273-bc89-ca22b9013e80'
(
    id Int32,
    movie_id Int32,
    company_id Int32,
    company_type_id Int32,
    note Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
