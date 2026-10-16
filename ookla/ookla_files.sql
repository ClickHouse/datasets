-- The load ledger: one row per published file, which is one access type in one quarter.
-- 64 files today, two more every quarter. Small enough to re-read, but the ledger is what makes
-- the row counts reconcilable - a quarter that landed short is visible rather than silent.
ATTACH TABLE datasets.ookla_files UUID '1a362743-e6a0-5970-b2dd-97f709fa8a47'
(
    type LowCardinality(String),
    quarter_start Date,
    key String,                                 -- the object key in Ookla's bucket
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (type, quarter_start)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
