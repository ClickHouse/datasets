-- Join Order Benchmark (IMDb snapshot) table aka_name.
ATTACH TABLE datasets.job_aka_name UUID '48320a35-e99f-5dab-aebd-a0d3f12059a8'
(
    id Int32,
    person_id Int32,
    name String,
    imdb_index Nullable(String),
    name_pcode_cf Nullable(String),
    name_pcode_nf Nullable(String),
    surname_pcode Nullable(String),
    md5sum Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
