-- Every table: its files, its rows and the months they cover.
SELECT table, count() AS files, sum(rows) AS rows_in_files, min(archive_month) AS first, max(archive_month) AS last
FROM aemo_files FINAL
GROUP BY table
ORDER BY rows_in_files DESC
LIMIT 1000;
