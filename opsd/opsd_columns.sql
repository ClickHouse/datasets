-- One row per column of the OPSD wide CSV: what it was called, and what this loader decided it
-- meant.
--
-- The source is 300 columns named like `DE_50hertz_wind_onshore_generation_actual`, and the only
-- way to read that is to know the vocabulary of variables and treat whatever is left as a zone.
-- Recording the decomposition rather than only its results means a column that OPSD adds, renames
-- or that this loader misreads is visible as a row here instead of as silently missing data.
ATTACH TABLE datasets.opsd_columns UUID '511351c0-89d7-5ae1-93b3-2effb8cfb58e'
(
    column String,                              -- the CSV header, verbatim
    country LowCardinality(String),             -- ISO-3166 alpha-2
    zone LowCardinality(String),                -- bidding zone or TSO, '' for a whole country
    variable LowCardinality(String),            -- one of the 15 stems below
    points UInt32                               -- non-null hours this column contributed
)
ENGINE = ReplacingMergeTree
ORDER BY column
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
