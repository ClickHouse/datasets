-- Every crawl, how much of it is loaded, and whether it adds up. Read from the two small tables
-- only, so it costs nothing: `pages` is the count Common Crawl publishes in its crawl statistics,
-- and the warc rows the loader recorded - each file's own Parquet footer count - should equal it.
SELECT
    c.crawl,
    toDate(c.fetch_from) AS started,
    c.warc_files + c.robotstxt_files + c.crawldiagnostics_files AS files,
    l.files AS loaded_files,
    l.warc_rows,
    c.pages AS published_pages,
    l.warc_rows = c.pages AS adds_up,
    l.robotstxt_rows,
    l.crawldiagnostics_rows,
    formatReadableSize(l.bytes) AS parquet
FROM common_crawl_crawls AS c
LEFT JOIN
(
    SELECT
        crawl,
        count() AS files,
        sumIf(rows, subset = 'warc') AS warc_rows,
        sumIf(rows, subset = 'robotstxt') AS robotstxt_rows,
        sumIf(rows, subset = 'crawldiagnostics') AS crawldiagnostics_rows,
        sum(bytes) AS bytes
    FROM common_crawl_index_files FINAL
    WHERE state = 'loaded'
    GROUP BY crawl
) AS l ON l.crawl = c.crawl
ORDER BY c.fetch_from DESC;
