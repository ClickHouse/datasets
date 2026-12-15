-- Where Rails is downloaded from, by country, over the last full year.
SELECT country_code, any(client_country) AS country, sum(count) AS downloads
FROM clickgems_downloads_per_day_by_version_by_country
WHERE gem = 'rails' AND date >= '2025-01-01' AND date < '2026-01-01'
GROUP BY country_code
ORDER BY downloads DESC
LIMIT 1000;
