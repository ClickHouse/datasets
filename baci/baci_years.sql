-- The load ledger: one row per (nomenclature, year), which is one source CSV.
--
-- A unit of work is a year, because that is how CEPII ships it - BACI_HS92_Y2020_V202501.csv -
-- and because a 258 million row load that has to start over from a network error is not a load.
-- `source_rows` is counted from the file and `rows_loaded` comes from query_log, so the monitor
-- has two independent numbers for the same insert and can see the failure that matters here: an
-- insert that exits zero having written nothing.
--
-- `version` is CEPII's release stamp, '202501'. A new release restates the whole history - the
-- reconciliation is re-estimated from scratch - so it is not something to append to, and this
-- column is how the loader notices that the table and the source are no longer the same vintage.
ATTACH TABLE datasets.baci_years UUID '11b1a56b-8537-5190-9c1b-8f9067ee0fe5'
(
    hs LowCardinality(String),
    year UInt16,
    version LowCardinality(String),             -- CEPII release, e.g. '202501'
    source_rows UInt64,                         -- lines in the CSV, header excluded
    rows_loaded UInt64,                         -- what query_log says the insert wrote
    bytes UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. ~29 rows.
ORDER BY (hs, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
