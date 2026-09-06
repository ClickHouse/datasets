-- Join Order Benchmark (IMDb snapshot) table company_type.
ATTACH TABLE datasets.job_company_type UUID '7e8eb5ad-2a08-50f5-a490-b4109b2e32cb'
(
    id Int32,
    kind String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
