-- The load ledger: one row per quarterly publication.
--
-- A unit of work is one quarter's zip, which is how the SEC ships it. Each of the four files has
-- its line count from the source and its inserted count from query_log, so the monitor has two
-- independent numbers per table per quarter and can see the failure that matters: an insert that
-- exits zero having written nothing.
--
-- Tags are counted but not reconciled the same way: sec_financials_tags is a ReplacingMergeTree
-- keyed on (tag, version), so the same us-gaap element arriving in 69 consecutive quarters
-- collapses to one row and the table is deliberately smaller than the sum of its loads.
ATTACH TABLE datasets.sec_financials_quarters UUID '1959911a-02fd-5b69-990e-af789c827d6a'
(
    quarter LowCardinality(String),             -- '2024q1', the SEC's own file name
    bytes UInt64,
    sub_rows UInt64,                            -- lines in sub.txt, header excluded
    num_rows UInt64,
    pre_rows UInt64,
    tag_rows UInt64,
    sub_loaded UInt64,                          -- what query_log says arrived
    num_loaded UInt64,
    pre_loaded UInt64,
    tag_loaded UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. ~69 rows.
ORDER BY quarter
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
