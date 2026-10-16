-- The load ledger: one row per monthly archive file.
--
-- WSPRnet publishes one file per month and never revises a finished one, so unlike the daily
-- datasets here a month is loaded exactly once and the ledger needs no array of days. What it does
-- need is the row count, because the failure that matters is not an error: it is an insert that
-- exits zero having written nothing, and the only way to see that is to have counted twice.
--
-- `bytes` is what the archive served, so a month re-published at a different size is visible.
ATTACH TABLE datasets.wspr_files UUID '604c1398-7bba-5040-bc0d-5902fb51bef7'
(
    month Date,                                 -- first day of the month the file covers
    file String,                                -- wsprspots-YYYY-MM.csv.gz
    bytes UInt64,                               -- compressed size as served
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY month
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
