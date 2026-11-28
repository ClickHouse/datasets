-- How much of a package's traffic is CI. linehaul has guessed it from the installer's environment since 2026-01-08.
SELECT month, ci, downloads, round(100 * downloads / sum(downloads) OVER (PARTITION BY month), 1) AS pct
FROM (
    SELECT toStartOfMonth(date) AS month, ci, count() AS downloads
    FROM clickpy_pypi
    WHERE project = 'clickhouse-connect' AND date >= '2026-01-08'
    GROUP BY month, ci)
ORDER BY month, ci;
