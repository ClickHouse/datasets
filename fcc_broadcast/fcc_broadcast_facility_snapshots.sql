-- The ledger of the live directory: one row per weekly harvest.
--
-- The directory has no export and no history, so this is the only record of how big each
-- harvest was, and the reconciliation the monitor needs: `listed_*` is what the FCC's own lists
-- said, `fetched` what came back, and `rows_loaded` what the insert wrote, measured from the
-- query log rather than by counting the table it is checked against.
ATTACH TABLE datasets.fcc_broadcast_facility_snapshots UUID '319ea7a8-d884-5762-af5e-1c482f78b6a5'
(
    snapshot_date Date,
    listed_tv UInt32,                           -- facilities in the TV getall list
    listed_fm UInt32,
    listed_am UInt32,
    requested UInt32,                           -- facility records asked for (all, unless narrowed)
    fetched UInt32,                             -- records returned
    not_found UInt32,                           -- listed, but the record endpoint did not know them
    failed UInt32,                              -- gave up after retries
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY snapshot_date
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
