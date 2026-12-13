-- The most downloaded Python packages of all time. One row per project, so this reads 2.5 million rows rather than trillions.
SELECT project, sum(count) AS downloads
FROM clickpy_pypi_downloads
GROUP BY project
ORDER BY downloads DESC
LIMIT 1000;
