-- How well each European TSO forecast its own load a day ahead, against the US operators in
-- datasets.eia930 — the same question, the other continent.
SELECT country,
       count() AS hours,
       round(avg(abs(forecast - actual) / actual) * 100, 2) AS mape_pct,
       round(avg(forecast - actual)) AS mean_bias_mw
FROM (
    SELECT time, country,
           maxIf(value, variable = 'load_forecast_entsoe_transparency') AS forecast,
           maxIf(value, variable = 'load_actual_entsoe_transparency') AS actual
    FROM opsd
    WHERE zone = '' AND time >= '2019-01-01' AND time < '2020-01-01'
    GROUP BY time, country
    HAVING forecast > 0 AND actual > 0
)
GROUP BY country
HAVING hours > 8000
ORDER BY mape_pct
LIMIT 25;
