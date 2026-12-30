-- The last two days in the 50Hertz zone, in average megawatts: a quarter-hour's MWh times four.
SELECT toStartOfHour(time) AS hour,
       round(4 * avgIf(value, category = 'actual_generation' AND series = 'wind_onshore')) AS wind_onshore_mw,
       round(4 * avgIf(value, category = 'actual_generation' AND series = 'photovoltaics')) AS solar_mw,
       round(4 * avgIf(value, category = 'actual_generation' AND series = 'lignite')) AS lignite_mw,
       round(4 * avgIf(value, category = 'actual_consumption' AND series = 'grid_load')) AS load_mw
FROM smard FINAL
WHERE region = '50Hertz' AND category IN ('actual_generation', 'actual_consumption')
  AND time >= now() - INTERVAL 2 DAY AND time < now()
GROUP BY hour
ORDER BY hour;
