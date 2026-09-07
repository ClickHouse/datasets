-- Every file changed in every commit of the ClickHouse repository, with the commit attributes repeated.
ATTACH TABLE datasets.clickhouse_file_changes UUID 'db226b40-c505-5af5-be75-9b93b4eee237'
(
    change_type Enum8('Add' = 1, 'Delete' = 2, 'Modify' = 3, 'Rename' = 4, 'Copy' = 5, 'Type' = 6),
    path LowCardinality(String),
    old_path LowCardinality(String),
    file_extension LowCardinality(String),
    lines_added UInt32,
    lines_deleted UInt32,
    hunks_added UInt32,
    hunks_removed UInt32,
    hunks_changed UInt32,
    commit_hash String,
    author LowCardinality(String),
    time DateTime,
    commit_message String,
    commit_files_added UInt32,
    commit_files_deleted UInt32,
    commit_files_renamed UInt32,
    commit_files_modified UInt32,
    commit_lines_added UInt32,
    commit_lines_deleted UInt32,
    commit_hunks_added UInt32,
    commit_hunks_removed UInt32,
    commit_hunks_changed UInt32
)
ENGINE = MergeTree
ORDER BY time
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
