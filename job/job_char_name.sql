-- Join Order Benchmark (IMDb snapshot) table char_name.
ATTACH TABLE datasets.job_char_name UUID 'bc54e221-a389-56bc-bfbb-b8ada3083ba5'
(
    id Int32,
    name String,
    imdb_index Nullable(String),
    imdb_id Nullable(Int32),
    name_pcode_nf Nullable(String),
    surname_pcode Nullable(String),
    md5sum Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
