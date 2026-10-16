-- The load ledger: one row per TAL-month, naming every day of it that has been loaded.
--
-- Same shape as rir_delegation_files and for the same reason: the current month is never
-- finished, so the loader has to return to a month it has already touched and take only the days
-- that are new. Recording the days exactly makes that an append - nothing deleted, nothing read
-- twice - and gives the monitor a second, independent count to reconcile against.
ATTACH TABLE datasets.rpki_files UUID '597a57a8-ebdf-534c-be00-d080e6380577'
(
    tal LowCardinality(String),
    month Date,
    days Array(Date),
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (tal, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
