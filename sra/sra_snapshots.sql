-- Which publication of each SRA source a load came from: one row per (table, source timestamp).
-- Written after the swap; both tables are replaced, not appended to, so a crash in between costs
-- a repeated load and never a double count.
ATTACH TABLE datasets.sra_snapshots UUID 'cfa4ab2c-c654-5db0-8a30-76764438404e'
(
    table_name LowCardinality(String),
    source_modified DateTime COMMENT 'Newest Last-Modified of the source objects',
    source_bytes UInt64,
    source_rows UInt64 COMMENT 'Rows the source holds, counted independently of the insert',
    rows UInt64 COMMENT 'Rows loaded',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, source_modified)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
