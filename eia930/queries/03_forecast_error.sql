-- How well each balancing authority forecasts its own demand. DF is the day-ahead forecast and D
-- is what actually happened, so the difference is a year of one operator's homework marked.
SELECT ba,
       count() AS hours,
       round(avg(abs(forecast - actual) / actual) * 100, 2) AS mape_pct,
       round(avg(forecast - actual)) AS mean_bias_mw
FROM (
    SELECT time, ba,
           sumIf(value, measure = 'DF') AS forecast,
           sumIf(value, measure = 'D')  AS actual
    FROM eia930
    WHERE measure IN ('D', 'DF') AND subregion = '' AND value IS NOT NULL
      AND time >= '2025-01-01' AND time < '2026-01-01'
    GROUP BY time, ba
    HAVING forecast > 0 AND actual > 0
)
GROUP BY ba
HAVING hours > 8000
ORDER BY mape_pct
LIMIT 25;
