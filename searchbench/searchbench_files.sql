-- Import ledger for `searchbench`: one row per Parquet part, written once the part is in.
--
--     SELECT count() AS parts, sum(rows) AS rows, formatReadableSize(sum(bytes)) AS parquet
--     FROM datasets.searchbench_files FINAL
ATTACH TABLE datasets.searchbench_files UUID '94972dc0-8ba4-5628-897c-a434e2dfc7de'
(
    part LowCardinality(String) COMMENT 'e.g. part_000.parquet',
    rows UInt64,
    bytes UInt64 COMMENT 'The Parquet file as it is served',
    first_time DateTime COMMENT 'Earliest Timestamp in the table when the part landed',
    last_time DateTime COMMENT 'Latest Timestamp in the table when the part landed',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY part
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
