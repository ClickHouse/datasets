-- Every commit of the ClickHouse repository with change statistics (produced by clickhouse-git-import).
ATTACH TABLE datasets.clickhouse_commits UUID '8c27f7ec-bebb-5101-9e0c-17c68d1b4c4f'
(
    hash String,
    author LowCardinality(String),
    time DateTime,
    message String,
    files_added UInt32,
    files_deleted UInt32,
    files_renamed UInt32,
    files_modified UInt32,
    lines_added UInt32,
    lines_deleted UInt32,
    hunks_added UInt32,
    hunks_removed UInt32,
    hunks_changed UInt32
)
ENGINE = MergeTree
ORDER BY time
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
