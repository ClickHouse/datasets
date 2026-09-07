-- File listing of every fetched repository archive: path, size and extension of every file at the default branch.
ATTACH TABLE datasets.github_repository_files UUID '7bdf4dbf-b9b0-5093-b48a-9c14636ae471'
(
    fetched_at DateTime,
    repo String,
    path String,
    size UInt64,
    extension LowCardinality(String) MATERIALIZED lower(extract(path, '\.([A-Za-z0-9]{1,10})$')),
    modified DateTime
)
ENGINE = MergeTree
ORDER BY (repo, path)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
