-- Day-over-day percentage change in new cases with an increase/decrease label.
WITH lagged AS
(
    SELECT *, lagInFrame(new_confirmed) OVER (PARTITION BY location_key ORDER BY date) AS previous_day
    FROM covid19 WHERE location_key = 'US_DC'
)
SELECT date, new_confirmed,
    if(previous_day = 0, 0, round((new_confirmed - previous_day) / previous_day * 100)) AS percent_change,
    multiIf(percent_change > 0, 'increase', percent_change = 0, 'no change', 'decrease') AS trend
FROM lagged ORDER BY date LIMIT 1000;
