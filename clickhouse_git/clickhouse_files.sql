-- Daily snapshots of file-level statistics of the ClickHouse repository (lines, code, comments, complexity per file),
-- computed with scc on the master branch as of each day since 2008.
ATTACH TABLE datasets.clickhouse_files UUID '673d1667-efe1-5f62-ae44-309b014215b0'
(
    time DateTime,
    language LowCardinality(String),
    path LowCardinality(String),
    filename LowCardinality(String),
    lines UInt32,
    code UInt32,
    comments UInt32,
    blanks UInt32,
    complexity UInt32,
    bytes UInt64
)
ENGINE = MergeTree
ORDER BY (time, path)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
