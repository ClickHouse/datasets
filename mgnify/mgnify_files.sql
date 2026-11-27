-- The ledger: one row per MGnify Parquet table loaded, with the row count of the Parquet file.
-- Not generated; gen-schema.sh leaves it alone.
ATTACH TABLE datasets.mgnify_files UUID 'f85fcc65-6bc8-55d8-80eb-8d2fda8fc5c5'
(
    file String,
    modified DateTime,
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (file, modified)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
