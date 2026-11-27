-- Which ChEMBL release the chembl_* tables hold: one row per (release, table) loaded, with the row
-- count of the SQLite table it was copied from. Not generated; gen-schema.sh leaves it alone.
ATTACH TABLE datasets.chembl_releases UUID 'e8f57f22-3f53-5440-b325-c5f3ff2bf82b'
(
    release UInt16,
    table_name String,
    source_rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (release, table_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
