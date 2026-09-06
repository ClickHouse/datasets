-- Join Order Benchmark (IMDb snapshot) table keyword.
ATTACH TABLE datasets.job_keyword UUID '5f96b993-f647-5c81-bbc1-06fdf9404c14'
(
    id Int32,
    keyword String,
    phonetic_code Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
