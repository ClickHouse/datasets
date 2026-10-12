-- The load ledger: one row per (feed, table, day) that has been extracted and loaded in full.
--
-- The RUM Archive is about 1,800 day-partitions across five page-load feeds plus the resources
-- table, each one a separate BigQuery extract and a separate read. A job that size will be
-- interrupted; a day is recorded here only after its INSERT returns, so a rerun skips what is
-- done. `bq_rows` is BigQuery's count for the partition, so the monitor can tell a short load
-- from a complete one.
ATTACH TABLE datasets.rum_archive_days UUID '890dde1a-0178-5501-bfe9-61c890fa8cb7'
(
    feed LowCardinality(String),
    target LowCardinality(String),   -- which ClickHouse table the day went into
    day Date,
    bq_rows UInt64,
    rows_loaded UInt64,
    parquet_bytes UInt64,            -- what the extract produced, before it was deleted again
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (target, feed, day)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
