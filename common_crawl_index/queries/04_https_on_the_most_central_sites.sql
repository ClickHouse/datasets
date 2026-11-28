-- How the hundred most central domains of the web moved from http to https, crawl by crawl.
-- "Most central" is harmonic centrality in the newest domain-level web graph - Common Crawl's own
-- ranking, built from the links between 100+ million domains. The IN list goes through the
-- index on url_host_registered_domain, so this reads a hundred domains' ranges, not the table.
WITH top AS
(
    SELECT arrayStringConcat(arrayReverse(splitByChar('.', domain_rev)), '.') AS domain
    FROM common_crawl_domain_ranks
    WHERE release = (SELECT argMax(release, last_month) FROM common_crawl_ranks_files FINAL
                     WHERE level = 'domain' AND state = 'loaded')
    ORDER BY harmonicc_pos
    LIMIT 100
)
SELECT
    crawl,
    count() AS pages,
    round(100 * countIf(url_protocol = 'https') / pages, 1) AS pct_https,
    bar(countIf(url_protocol = 'https') / pages, 0, 1, 40) AS chart
FROM common_crawl_index
WHERE url_host_registered_domain IN (SELECT domain FROM top)
  AND subset = 'warc'
GROUP BY crawl
ORDER BY crawl;
