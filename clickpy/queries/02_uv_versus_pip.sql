-- How uv is taking over from pip. Monthly downloads of requests by installer, since uv appeared in 2024.
SELECT month, installer, downloads, round(100 * downloads / sum(downloads) OVER (PARTITION BY month), 1) AS pct
FROM (
    SELECT toStartOfMonth(date) AS month, installer, sum(count) AS downloads
    FROM clickpy_pypi_downloads_per_day_by_version_by_installer_by_type
    WHERE project = 'requests' AND date >= '2024-01-01' AND installer IN ('pip', 'uv', 'poetry', 'pdm', 'bandersnatch')
    GROUP BY month, installer)
ORDER BY month, downloads DESC;
