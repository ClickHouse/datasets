-- The websites with the most pages in FineWeb. Every snapshot counts separately, so a site crawled every time appears many times over.
SELECT domain, count() AS pages, uniqExact(dump) AS snapshots, sum(token_count) AS tokens
FROM fineweb
GROUP BY domain
ORDER BY pages DESC
LIMIT 1000
SETTINGS optimize_aggregation_in_order = 1;
