-- Which dump snapshot the table was built from.
SELECT snapshot, count() AS files, sum(rows) AS rows, formatReadableSize(sum(bytes)) AS compressed
FROM mediawiki_history_files
GROUP BY snapshot;
