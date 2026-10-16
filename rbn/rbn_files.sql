-- The load ledger: one row per month, naming exactly the days loaded.
--
-- A month is the unit of work because a day is ~400,000 rows and there are 6,400 of them; a month
-- is thirty small zips fetched together and inserted once. The `days` array is what makes the
-- current month re-loadable without duplication: the loader comes back to it every morning and
-- takes only the days it does not already have, which is an append rather than a reload.
--
-- `source_rows` is RBN's own count. Most daily files end with a footer line reading "(402741 rows)"
-- - the number of data rows the file contains, written by whatever generates it - so there is a
-- third counter here that does not come from us at all: the source says how many rows it sent, the
-- ledger says how many we inserted, and the table says how many are there. Not every day has the
-- footer (the 2009 files do not), so it is 0 where the source did not say.
ATTACH TABLE datasets.rbn_files UUID '16d3f474-bfa3-5c7e-9186-a747d6a96e2b'
(
    month Date,                                 -- first day of the month
    days Array(Date),                           -- exactly the days loaded, ascending
    bytes UInt64,                               -- cumulative compressed bytes fetched
    source_rows UInt64,                         -- cumulative, from the files' own footer lines
    rows_loaded UInt64,                         -- cumulative, from query_log
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY month
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
