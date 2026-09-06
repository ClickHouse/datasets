-- Join Order Benchmark (IMDb snapshot) table kind_type.
ATTACH TABLE datasets.job_kind_type UUID '4f757666-0ee6-59b2-805a-af3a8ebb7765'
(
    id Int32,
    kind String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
