-- The load ledger: one row per table per source day per load, saying which files of
-- s3://aws-public-blockchain/v1.0/eth/ the day was read from and how many rows it gave.
--
-- A day is pending when its current listing - the names, sizes and ETags of the files under
-- date=YYYY-MM-DD/ - does not match the fingerprint of its newest row here. That covers new days
-- and the past days AWS rewrites (a handful a year), which are reloaded and replace the old rows
-- through the ReplacingMergeTree of each table. Older rows for the same day are kept, as history.
--
-- Written after the unit is complete in its staging table and before it is moved into the table,
-- naming the staging table. A run that dies between the two finds the staging table still
-- holding rows that the ledger vouches for, and finishes the move; one that dies before the
-- ledger row finds a staging table nobody vouches for, and drops it. So nothing is loaded twice
-- and nothing recorded is missing.
--
-- `rows` is what the staging table held for that day, checked against the source's own count,
-- the Parquet row count of the day's files.
ATTACH TABLE datasets.ethereum_days UUID 'ac49c20c-7b7d-55f1-bd8c-7aa416d630c6'
(
    table LowCardinality(String) COMMENT 'ethereum_blocks, ethereum_transactions, ethereum_logs, ethereum_token_transfers, ethereum_traces or ethereum_contracts',
    date Date COMMENT 'The source partition, date=YYYY-MM-DD',
    files UInt16 COMMENT 'Parquet files under the partition',
    bytes UInt64 COMMENT 'Their total size',
    fingerprint UInt64 COMMENT 'cityHash64 of the sorted (file name, size, ETag) list',
    source_modified DateTime COMMENT 'Newest Last-Modified among the files',
    rows UInt64 COMMENT 'Rows this day contributed to the table',
    staging String COMMENT 'The staging table the unit was built in',
    loaded_at DateTime64(3)
)
ENGINE = MergeTree
ORDER BY (table, date, loaded_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
