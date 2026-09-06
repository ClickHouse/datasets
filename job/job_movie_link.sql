-- Join Order Benchmark (IMDb snapshot) table movie_link.
ATTACH TABLE datasets.job_movie_link UUID '4487890b-d18f-523c-adbd-37da6011f4d9'
(
    id Int32,
    movie_id Int32,
    linked_movie_id Int32,
    link_type_id Int32
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
