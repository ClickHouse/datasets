-- The load ledger: one row per UTC day fetched from the plays API.
--
-- `api_total` is what the API itself says the day holds - the `total` of the first page of the
-- day's query - and `rows_fetched` is how many distinct plays the pages actually delivered. The
-- two agree to the play on every closed day measured (2019-07-01: 2,557 and 2,557), so a closed
-- day where they differ is a paging fault and the loader refuses to record it. `rows_loaded` is
-- the insert's written_rows from query_log, counted on the other side of the wire.
--
-- The monitor reconciles this against the plays table day by day. A day is reloaded on every run
-- until it has been fetched at least two days after it ended (see abc_radio_pending_days), and the
-- newest row for a day wins.
ATTACH TABLE datasets.abc_radio_days UUID '75dbb738-797c-59bd-ae03-9560a18cca99'
(
    day Date COMMENT 'the UTC day, 00:00:00 to 23:59:59',
    api_total UInt32 COMMENT 'the API''s own count of plays in the day',
    rows_fetched UInt32 COMMENT 'distinct play ids in the pages fetched',
    rows_loaded UInt64 COMMENT 'rows the insert wrote, from query_log',
    pages UInt16,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY day
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
