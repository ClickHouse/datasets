-- Join Order Benchmark (IMDb snapshot) table person_info.
ATTACH TABLE datasets.job_person_info UUID 'bf21e984-00f1-5a3e-9d50-7e628adc4ad2'
(
    id Int32,
    person_id Int32,
    info_type_id Int32,
    info String,
    note Nullable(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
