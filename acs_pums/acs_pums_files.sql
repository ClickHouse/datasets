-- The load ledger: one row per published zip.
--
-- A unit of work is one (vintage, period, record type, state) - about 830 of them - which is
-- exactly how the Census Bureau publishes. The data tables are not partitioned, so a unit is
-- appended and this ledger is the only thing that says whether one is in. `rows` comes from
-- query_log rather than from the loader, so the monitor can reconcile two independent counts of
-- the same insert.
ATTACH TABLE datasets.acs_pums_files UUID '68ce55ca-b8c1-59fa-834e-04d8513b7079'
(
    vintage UInt16,
    period LowCardinality(String),
    record_type LowCardinality(String),         -- 'person' or 'household'
    state LowCardinality(String),               -- the two-letter code in the file name, 'ri', 'pr', …
    rows UInt64,                                -- from query_log
    source_rows UInt64,                         -- lines in the CSV, minus the header
    columns UInt16,                             -- how many the file actually had
    bytes UInt64,                               -- the zip as published
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (vintage, period, record_type, state)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
