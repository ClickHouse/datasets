-- The ledger of the CDBS snapshot: one row per .dat file loaded.
--
-- CDBS is frozen - the last bundle is of 2024-01-10 - so this is written once per table. It is
-- what the monitor reconciles against: `records` is the line count of the file, `rows_loaded` what
-- the insert wrote according to the query log, and the table must hold exactly that.
ATTACH TABLE datasets.fcc_broadcast_cdbs_files UUID '39908b3b-b3b6-5e0b-8a33-a4fed25fb5e6'
(
    table_name LowCardinality(String),          -- the CDBS file, without .dat
    snapshot_date Date,                         -- when the FCC wrote the bundle
    file_bytes UInt64,
    records UInt64,                             -- lines in the file
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY table_name
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
