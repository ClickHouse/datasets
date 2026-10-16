-- The load ledger: one row per collector-day of one kind.
--
-- 'files' matters here in a way it does not for the other datasets. A day of updates is 96 files
-- for a RouteViews collector and 288 for a RIS one, and a collector that was down for six hours
-- genuinely published fewer. A short day that is short because the archive is short should look
-- different from one that is short because the loader gave up, so both the file count and the row
-- count are recorded and the monitor reconciles the rows against the table.
ATTACH TABLE datasets.bgp_files UUID '02bd6ef7-ced7-5116-8aef-77c0af58c13f'
(
    kind LowCardinality(String),                -- ribs or updates
    collector LowCardinality(String),
    day Date,
    files UInt32,                               -- MRT files read
    compressed_bytes UInt64,
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, collector, day)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
