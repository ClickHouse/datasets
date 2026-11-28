-- Which web graph rank files are in common_crawl_host_ranks and common_crawl_domain_ranks: one row
-- per release and level.
--
-- A release is loaded into a staging table of its own and moved in whole, with the same two-state
-- protocol as common_crawl_index_files: a 'moving' row just before the move, a 'loaded' row after
-- it, the newest row winning (read with FINAL). A release left at 'moving' by a crash is settled by
-- the next run from whether its staging table still holds the rows.
ATTACH TABLE datasets.common_crawl_ranks_files UUID 'f36a506f-fce7-5d91-ac00-b3e4721d2454'
(
    level LowCardinality(String) COMMENT 'host or domain',
    release String COMMENT 'Web graph release, e.g. cc-main-2026-sep-oct-nov',
    last_month Date COMMENT 'First day of the last month of crawls the release was built from, read from its name: 2026-11-01 for cc-main-2026-sep-oct-nov, 2026-02-01 for cc-main-2025-26-dec-jan-feb. The way to find the newest release',
    url String COMMENT 'The ranks file',
    bytes UInt64 COMMENT 'Size of the gzipped file',
    rows UInt64 COMMENT 'Rows loaded: every line of the file but its header',
    state LowCardinality(String) COMMENT 'moving: staged and about to be moved into the table; loaded: in the table',
    staging String COMMENT 'The staging table the release was built in',
    updated DateTime64(6, 'UTC')
)
ENGINE = ReplacingMergeTree(updated)
ORDER BY (level, release)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
