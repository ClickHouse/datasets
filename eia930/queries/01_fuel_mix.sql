-- The US generation mix by year, as the balancing authorities reported it hour by hour.
-- The story of the last decade in one query: coal down, gas flat, wind and solar up.
SELECT toYear(time) AS year,
       round(sumIf(value, fuel = 'COL') / 1e6) AS coal_twh,
       round(sumIf(value, fuel = 'NG')  / 1e6) AS gas_twh,
       round(sumIf(value, fuel = 'NUC') / 1e6) AS nuclear_twh,
       round(sumIf(value, fuel = 'WND') / 1e6) AS wind_twh,
       round(sumIf(value, fuel = 'SUN') / 1e6) AS solar_twh,
       round(sumIf(value, fuel = 'WAT') / 1e6) AS hydro_twh
FROM eia930
WHERE measure = 'NG' AND fuel != '' AND value IS NOT NULL
GROUP BY year
ORDER BY year;
