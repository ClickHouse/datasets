-- Join Order Benchmark (IMDb snapshot) table company_name.
ATTACH TABLE datasets.job_company_name UUID '26a7e412-2d92-5a66-b7ea-7b7091593b9a'
(
    id Int32,
    name String,
    country_code Nullable(String),
    imdb_id Nullable(Int32),
    name_pcode_nf Nullable(String),
    name_pcode_sf Nullable(String),
    md5sum Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
