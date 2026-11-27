-- The ledger: one row per STRING file loaded, with the data lines it had. STRING is a versioned,
-- frozen release (v12.0); each table is loaded once from its file.
ATTACH TABLE datasets.string_files UUID 'c1d2ad19-14a2-54f8-b2fc-6111cc829853'
(
    file String,
    table_name LowCardinality(String),
    bytes UInt64,
    lines UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
