-- Where a site sends the crawler: the crawldiagnostics subset keeps every non-200 answer since
-- CC-MAIN-2016-36, and fetch_redirect (from CC-MAIN-2019-47) holds the Location of a redirect.
-- Grouped by the target's host, it shows a site's migrations - http to https, www to bare
-- domain, one domain folded into another - and when each happened.
SELECT
    crawl,
    domain(fetch_redirect) AS redirects_to,
    fetch_status,
    count() AS redirects
FROM common_crawl_index
WHERE url_host_registered_domain = 'github.com'
  AND subset = 'crawldiagnostics'
  AND fetch_redirect IS NOT NULL
GROUP BY crawl, redirects_to, fetch_status
ORDER BY crawl, redirects DESC
LIMIT 5 BY crawl;
