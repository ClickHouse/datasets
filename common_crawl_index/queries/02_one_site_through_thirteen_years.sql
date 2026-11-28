-- One site in every crawl since 2013: how many of its pages Common Crawl fetched, how many hosts
-- they came from, how much went to https, and what the pages were written in. The sort key starts
-- with the registered domain, so this reads one contiguous range however large the table is.
-- content_languages is NULL before CC-MAIN-2018-39, when Common Crawl started detecting it.
SELECT
    crawl,
    countIf(subset = 'warc') AS pages,
    uniqExactIf(url_host_name, subset = 'warc') AS hosts,
    round(100 * countIf(subset = 'warc' AND url_protocol = 'https') / pages, 1) AS pct_https,
    countIf(subset = 'crawldiagnostics' AND fetch_status BETWEEN 300 AND 399) AS redirects,
    countIf(subset = 'crawldiagnostics' AND fetch_status = 404) AS not_found,
    topKIf(3)(splitByChar(',', ifNull(content_languages, ''))[1], subset = 'warc' AND content_languages IS NOT NULL) AS main_languages
FROM common_crawl_index
WHERE url_host_registered_domain = 'wikipedia.org'
GROUP BY crawl
ORDER BY crawl;
