-- Join Order Benchmark (IMDb snapshot) table info_type.
ATTACH TABLE datasets.job_info_type UUID '97313dfd-2226-5cb1-ac9d-f2f98bcec7d0'
(
    id Int32,
    info String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
