-- The load ledger: one row per weekly snapshot loaded.
--
-- The FCC serves only the current week's file and keeps no archive of past ones, so this table is
-- the only record of which snapshots have passed through here and how big each was. It is also the
-- reconciliation the monitor needs: a loader that replaces a table and writes nothing is the
-- failure that matters, and two counters are the only way to see it.
--
-- `file_creation_date` is the FCC's own, read from the `counts` member of the zip, which is a more
-- honest timestamp than when we downloaded it.
ATTACH TABLE datasets.fcc_amateur_files UUID '9e9fb84a-b399-5498-aee7-bb0bd2c83fcd'
(
    snapshot_date Date,                         -- the FCC's file creation date
    bytes UInt64,                               -- the zip as served
    licenses_loaded UInt64,
    history_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY snapshot_date
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
