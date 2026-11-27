-- The ledger for interpro_matches: one row per release Parquet file loaded, with the row count the
-- release's manifest states for it. A file is pending until it has a row for the current release.
ATTACH TABLE datasets.interpro_files UUID '65ec8c57-41e3-57cd-a800-52aa2eb3ddbf'
(
    release String,
    file String,
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (release, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
