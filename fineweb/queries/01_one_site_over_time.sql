-- How one website grew in Common Crawl, snapshot by snapshot. The domain leads the sort key, so this reads one range of the table.
SELECT dump, count() AS pages, sum(token_count) AS tokens
FROM fineweb
WHERE domain = 'clickhouse.com'
GROUP BY dump
ORDER BY dump;
