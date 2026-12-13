-- Where pandas is installed from. Downloads by country over the last 30 days, with the country names.
SELECT c.name AS country, sum(d.count) AS downloads
FROM clickpy_pypi_downloads_per_day_by_version_by_country AS d
LEFT JOIN clickpy_countries AS c ON c.code = d.country_code
WHERE d.project = 'pandas' AND d.date >= today() - 30
GROUP BY country
ORDER BY downloads DESC
LIMIT 1000;
