-- The news sites with the most pages in FineWeb: the hosts that start with `news.`. Every snapshot counts separately, so a site crawled every time appears many times over.
--
-- The host leads the sort key, so this reads 80 million rows out of 26 billion. Without the filter
-- it ranks every site, and has to read the whole table.
SELECT domain, count() AS pages, uniqExact(dump) AS snapshots, sum(token_count) AS tokens
FROM fineweb
WHERE startsWith(domain, 'news.')
GROUP BY domain
ORDER BY pages DESC
LIMIT 1000;
