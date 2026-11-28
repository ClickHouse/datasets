-- Daily downloads of the ClickHouse Python clients. The weekly rhythm is CI: weekends are quieter.
SELECT date, project, sum(count) AS downloads
FROM clickpy_pypi_downloads_per_day
WHERE project IN ('clickhouse-connect', 'clickhouse-driver', 'chdb') AND date >= today() - 90
GROUP BY date, project
ORDER BY date, project;
