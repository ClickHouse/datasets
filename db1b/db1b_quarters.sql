-- The load ledger: one row per table and quarter that has been loaded, with the row count the
-- loader saw and the BTS file it came from.
--
-- The loader treats a quarter as done when it has a row here, and writes the row only after the
-- insert has been checked against the table. The monitor reconciles `rows` with the tables
-- quarter by quarter, so a quarter loaded twice or half-loaded shows up as a mismatch.
ATTACH TABLE datasets.db1b_quarters UUID 'cf4c304d-caf4-5ea9-bd81-246f452df8ad'
(
    table_name LowCardinality(String) COMMENT 'db1b_tickets, db1b_markets or db1b_coupons',
    year UInt16,
    quarter UInt8,
    rows UInt64 COMMENT 'Rows inserted, from query_log, equal to the data lines in the file',
    source_file String,
    source_bytes UInt64 COMMENT 'Size of the BTS zip',
    source_last_modified DateTime COMMENT 'Last-Modified of the BTS zip',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, year, quarter)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
