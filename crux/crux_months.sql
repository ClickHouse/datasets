-- The load ledger: one row per CrUX month that has been read out of BigQuery in full.
--
-- 107 monthly tables, each an hour of paginated REST reads, is a job that will be interrupted.
-- A month is recorded here only after its INSERT has returned, so a rerun skips what is done and
-- redoes what was in flight. `bq_rows` is BigQuery's own row count for the table, taken before
-- reading; comparing it with `rows_loaded` is how the monitor knows a month arrived complete.
ATTACH TABLE datasets.crux_months UUID '11e59968-7565-57f2-be78-8c0146d3043d'
(
    month Date,
    bq_table String,                 -- the BigQuery table id, YYYYMM
    bq_rows UInt64,                  -- rows BigQuery reports for it
    bq_bytes UInt64,                 -- its logical size, uncompressed
    rows_loaded UInt64,
    columns_present Array(String),   -- which CrUX columns that month's schema had
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY month
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
