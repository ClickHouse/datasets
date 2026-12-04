-- What is loaded: every uci_ table, its rows and its size on disk.
SELECT name AS table, total_rows AS rows, formatReadableSize(total_bytes) AS size
FROM system.tables
WHERE database = currentDatabase() AND name LIKE 'uci\_%'
ORDER BY total_rows DESC;
