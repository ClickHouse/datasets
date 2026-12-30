-- How far off the day-ahead wind forecast is, by control area and year: the mean absolute error as a percentage of the wind that blew.
SELECT region,
       toYear(time, 'Europe/Berlin') AS year,
       round(100 * avg(abs(forecast - actual)) / avg(actual), 1) AS error_percent
FROM
(
    SELECT region, time,
           sumIf(value, category = 'forecasted_generation_day_ahead') AS forecast,
           sumIf(value, category = 'actual_generation') AS actual
    FROM smard FINAL
    WHERE category IN ('forecasted_generation_day_ahead', 'actual_generation')
      AND series = 'wind_onshore'
      AND region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW')
    GROUP BY region, time
    HAVING uniqExact(category) = 2
)
GROUP BY region, year
ORDER BY region, year;
