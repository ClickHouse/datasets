-- The logs, and how many entries each says it has in its newest signed tree head.
SELECT domain(provider) AS host, provider, kind, tree_size, sth_timestamp, bar(tree_size, 0, 7e9, 40) AS chart
FROM certificate_transparency_logs FINAL
ORDER BY tree_size DESC
LIMIT 1000;
