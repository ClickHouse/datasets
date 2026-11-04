-- 5-day centered moving average of new cases per location (window function).
SELECT
    location_key, date, new_confirmed,
    avg(new_confirmed) OVER (PARTITION BY location_key ORDER BY date ROWS BETWEEN 2 PRECEDING AND 2 FOLLOWING) AS cases_smoothed
FROM covid19
WHERE location_key = 'US_DC'
ORDER BY date
LIMIT 1000;
