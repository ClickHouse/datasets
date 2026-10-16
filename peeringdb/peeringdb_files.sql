-- The load ledger: one row per daily dump, with the row count of every entity it produced.
-- A dump that parsed but landed nothing is the failure that matters, and this is what sees it.
ATTACH TABLE datasets.peeringdb_files UUID 'd306c2ab-0eb8-5d6f-9398-715adb3f82e3'
(
    snapshot_date Date,
    key String,                                 -- the object path in CAIDA's archive
    rows_loaded UInt64,                         -- summed over all twelve entity tables
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY snapshot_date
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
