-- The ledger: one row per phenotype file loaded, with its line count (counted by the loader from the
-- stream it inserted) and the size the manifest gives.
ATTACH TABLE datasets.pan_ukb_files UUID 'e4578868-e339-5f3f-8e7e-a634132456a0'
(
    phenotype String,
    file String,
    bytes UInt64,
    records UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY phenotype
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
