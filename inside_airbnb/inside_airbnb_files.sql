-- The load ledger: one row per (area, snapshot, file) the loader has finished with.
--
-- A unit is pending until it has a row here, and the row is written only after the insert has
-- returned and its row count matched the file's. An insert interrupted before that is undone on
-- the next attempt by dropping the parts its deterministic query id created, so a unit can never
-- be in the table twice.
--
-- `status = 'missing'` is a snapshot known only from an old copy of the Inside Airbnb website
-- whose file the server no longer has (S3 answers 403 for a key that does not exist). Those are
-- not retried. A snapshot the live site lists is never marked missing: a refusal there is an
-- error and stops the load.
--
-- `status = 'empty'` is a file the source published with a header and no rows
-- (switzerland/vd/vaud 2025-06-06 calendar is one).
--
-- `rows` is what the insert wrote according to query_log. For the reviews table that is rows
-- *offered*, not kept - the ReplacingMergeTree collapses repeats across snapshots.
ATTACH TABLE datasets.inside_airbnb_files UUID '8f4d440c-a2f8-5691-9236-37f5b9bfc439'
(
    area LowCardinality(String),
    snapshot_date Date,
    file LowCardinality(String) COMMENT 'listings, calendar or reviews',
    url String,
    status LowCardinality(String) COMMENT 'loaded, empty (header only) or missing (gone from the server)',
    bytes UInt64 COMMENT 'Compressed size downloaded',
    rows UInt64 COMMENT 'Rows written, from query_log',
    header Array(String) COMMENT 'The file''s column names, in order',
    query_id String,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (area, snapshot_date, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
