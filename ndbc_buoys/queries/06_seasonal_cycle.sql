-- The seasonal cycle of air and water temperature, and how the ocean lags the atmosphere.
SELECT
    toMonth(time) AS month,
    round(avg(air_temp), 2) AS air,
    round(avg(water_temp), 2) AS water,
    round(avg(water_temp) - avg(air_temp), 2) AS water_minus_air
FROM ndbc_observations
WHERE air_temp IS NOT NULL AND water_temp IS NOT NULL AND station IN ('46001','41001','51001')
GROUP BY month
ORDER BY month;
