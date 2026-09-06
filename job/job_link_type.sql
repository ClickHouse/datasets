-- Join Order Benchmark (IMDb snapshot) table link_type.
ATTACH TABLE datasets.job_link_type UUID '43e2aa03-437d-5c93-9f65-e6f116058bf3'
(
    id Int32,
    link String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
