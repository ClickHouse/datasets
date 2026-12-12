-- The US amateur population over forty years, by operator class, as the FCC's own grant dates
-- record it. The Technician class was created in its modern form in 1991 and took over.
SELECT toYear(grant_date) AS year, operator_class, count() AS granted
FROM fcc_amateur_licenses
WHERE grant_date IS NOT NULL AND operator_class != ''
GROUP BY year, operator_class
ORDER BY year, granted DESC
FORMAT Chart
SETTINGS chart_series = 'operator_class';
