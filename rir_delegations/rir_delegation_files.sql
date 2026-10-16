-- The load ledger: one row per registry-month, naming every day of it that has been loaded.
--
-- A month is the unit of work because a day is only ~260,000 rows and there are about 40,000
-- registry-days in the archive; a month is thirty small files fetched together and inserted once.
--
-- 'days' is the point of the table. The current month is never finished - the registries publish
-- another file every morning - so the loader has to come back to a month it has already touched
-- and take only what is new. Recording the exact days makes that an append: nothing is deleted,
-- nothing is read twice, and the data table needs no deduplication engine to stay correct after an
-- interrupted run. It is also what the monitor reconciles against, so a day that silently loaded
-- nothing is visible as a disagreement rather than invisible.
ATTACH TABLE datasets.rir_delegation_files UUID '65df76cd-d042-54a2-aa2d-ecaba610f539'
(
    registry LowCardinality(String),
    month Date,                                 -- first day of the month
    days Array(Date),                           -- exactly the days loaded, ascending
    extended UInt32,                            -- how many of them were the extended format
    rows_loaded UInt64,                         -- cumulative over those days
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (registry, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
