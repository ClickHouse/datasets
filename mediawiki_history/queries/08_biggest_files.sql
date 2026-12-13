-- The biggest files the table was built out of.
SELECT wiki_db, time_range, rows, formatReadableSize(bytes) AS compressed
FROM mediawiki_history_files
ORDER BY bytes DESC
LIMIT 1000;
