-- Join Order Benchmark (IMDb snapshot) table name.
ATTACH TABLE datasets.job_name UUID 'c319c628-3ccd-52c2-8324-4a0762254873'
(
    id Int32,
    name String,
    imdb_index Nullable(String),
    imdb_id Nullable(Int32),
    gender Nullable(String),
    name_pcode_cf Nullable(String),
    name_pcode_nf Nullable(String),
    surname_pcode Nullable(String),
    md5sum Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
