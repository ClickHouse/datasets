-- The load ledger: one row per CSV in the published archive.
--
-- The archive is partitioned by household - 168 files, about 35 households and a million readings
-- each, in ascending id order - so a file is a clean unit of work and an append rather than a
-- replace. The split is on the row count rather than on a household, so one household straddles
-- each of the 167 boundaries and is counted in both ledger rows; that is why these counts sum to
-- 5,733 against the table's 5,566, and the monitor allows for exactly that and no more. `households` and `rows` are counted from the insert itself
-- (query_log) rather than from the loader, so the monitor can reconcile the ledger against the
-- table and notice the failure that is not an error: an insert that returned without writing.
ATTACH TABLE datasets.london_smart_meters_files UUID 'c444c48f-a1da-569c-a226-8c3d11846ec9'
(
    file String,                                -- the member name inside the zip
    households UInt32,
    rows UInt64,                                -- from query_log
    nulls UInt64,                               -- readings the source published as `Null`
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'london_smart_meters', refresh_parts_interval = 86400;
