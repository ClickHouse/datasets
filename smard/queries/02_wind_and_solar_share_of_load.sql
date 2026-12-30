-- Wind and solar as a share of consumption, by year and control area. Above 100 the zone produced more than it used.
SELECT toYear(time, 'Europe/Berlin') AS year,
       region,
       round(100 * sumIf(value, category = 'actual_generation')
                 / sumIf(value, category = 'actual_consumption'), 1) AS wind_and_solar_percent
FROM smard FINAL
WHERE region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW')
  AND ((category = 'actual_generation' AND series IN ('wind_onshore', 'wind_offshore', 'photovoltaics'))
    OR (category = 'actual_consumption' AND series = 'grid_load'))
GROUP BY year, region
ORDER BY year, region;
