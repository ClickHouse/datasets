-- The crawl's ledger: one row per endpoint per month of posting, each time it is loaded.
--
-- The LDA API has no bulk download; the loader reads it page by page, a month of `dt_posted` at a
-- time per endpoint (filings, contributions), plus `early` (posted before 1999) and `future`. A
-- row is written after the month's rows are in all its tables; a crash in between reloads the
-- month, and the ReplacingMergeTree tables absorb the repeat. `api_count` is the API's own count
-- for the month at the time, `records` the distinct filings the pages held; the loader requires
-- the two to be equal before it inserts anything.
ATTACH TABLE datasets.senate_lda_units UUID '375ac75b-9c6f-553e-be19-658738f07919'
(
    endpoint LowCardinality(String) COMMENT 'filings or contributions',
    unit LowCardinality(String) COMMENT 'YYYY-MM of dt_posted, early or future',
    query String COMMENT 'The API filter that defines the unit',
    api_count UInt64,
    records UInt64,
    fetched_at DateTime COMMENT 'When the fetch of this unit began',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (endpoint, unit)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
