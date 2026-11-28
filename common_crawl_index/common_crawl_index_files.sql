-- Which Parquet files of Common Crawl's columnar index are in common_crawl_index: one row per file,
-- the ledger the loader resumes from and the monitor reconciles against.
--
-- A unit of work is a batch of files of one crawl and subset, built in a staging table of its own
-- and moved into common_crawl_index whole. Every file gets a row with state 'moving' just before
-- the move and one with state 'loaded' after it; the newest row wins (ReplacingMergeTree on
-- `updated`), so read it with FINAL. A file left at 'moving' by a crash is settled by the next run
-- from whether its staging table still holds its rows - the move is atomic, so either it does and
-- the move is repeated, or it does not and the move had happened.
--
-- `rows` is the file's own row count from its Parquet footer, and the insert must have written
-- exactly that many rows before the file is recorded at all.
ATTACH TABLE datasets.common_crawl_index_files UUID 'd5586a15-3269-562f-ab5a-f12bff656eb8'
(
    crawl LowCardinality(String),
    subset LowCardinality(String),
    path String COMMENT 'Key of the Parquet file, relative to https://data.commoncrawl.org/',
    bytes UInt64 COMMENT 'Size of the Parquet file',
    rows UInt64 COMMENT 'Rows in the file, from its Parquet footer; the insert wrote exactly this many',
    state LowCardinality(String) COMMENT 'moving: staged and about to be moved into the table; loaded: in the table',
    staging String COMMENT 'The staging table the file was built in',
    updated DateTime64(6, 'UTC')
)
ENGINE = ReplacingMergeTree(updated)
ORDER BY (crawl, subset, path)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
