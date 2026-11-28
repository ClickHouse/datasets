-- Every crawl Common Crawl has published, from its own catalogue (index.commoncrawl.org/collinfo.json),
-- with how many Parquet files of the columnar index each subset has.
--
-- The four oldest crawls (2008-2012, ARC format) have no columnar index and no rows in
-- common_crawl_index; every crawl since CC-MAIN-2013-20 does. `pages` is the page count
-- Common Crawl publishes in its crawl statistics, which is the row count of the 'warc' subset.
--
-- Rebuilt whole on every update.
--
-- Common Crawl Foundation - Common Crawl Terms of Use (https://commoncrawl.org/terms-of-use).
ATTACH TABLE datasets.common_crawl_crawls UUID 'fc265cdc-51fc-50c0-abdb-0fa4ed1bd780'
(
    crawl String COMMENT 'Crawl identifier, e.g. CC-MAIN-2026-47',
    name String COMMENT 'Common Crawl''s name for it, e.g. November 2026 Index',
    fetch_from DateTime('UTC') COMMENT 'First fetch of the crawl',
    fetch_to DateTime('UTC') COMMENT 'Last fetch of the crawl',
    cdx_api String COMMENT 'The crawl''s CDX server endpoint',
    warc_files UInt16 COMMENT 'Parquet files of the warc subset in the columnar index; 0 when there is no columnar index',
    robotstxt_files UInt16 COMMENT 'Parquet files of the robotstxt subset (from CC-MAIN-2016-36)',
    crawldiagnostics_files UInt16 COMMENT 'Parquet files of the crawldiagnostics subset (from CC-MAIN-2016-36)',
    pages Nullable(UInt64) COMMENT 'Pages in the crawl as published in cc-crawl-statistics (= rows of the warc subset)',
    urls Nullable(UInt64) COMMENT 'Distinct URLs in the crawl as published in cc-crawl-statistics'
)
ENGINE = MergeTree
ORDER BY crawl
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
