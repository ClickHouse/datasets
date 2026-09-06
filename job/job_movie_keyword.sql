-- Join Order Benchmark (IMDb snapshot) table movie_keyword.
ATTACH TABLE datasets.job_movie_keyword UUID 'cd90355a-9854-5053-881f-71ebba4ba605'
(
    id Int32,
    movie_id Int32,
    keyword_id Int32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
