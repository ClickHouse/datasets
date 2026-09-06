-- Which dump snapshot the table was built from, and the biggest files it came out of.
SELECT snapshot, count() AS files, sum(rows) AS rows, formatReadableSize(sum(bytes)) AS compressed
FROM mediawiki_history_files
GROUP BY snapshot;

SELECT wiki_db, time_range, rows, formatReadableSize(bytes) AS compressed
FROM mediawiki_history_files
ORDER BY bytes DESC
LIMIT 10;
