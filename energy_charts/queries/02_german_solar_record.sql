-- The rise of German solar, as a share of the country's own load, hour by hour across the years.
-- The middle of the day in June now looks nothing like it did in 2015.
SELECT toYear(time) AS year,
       round(maxIf(value, series = 'solar') / 1000, 1) AS peak_solar_gw,
       round(avgIf(value, series = 'solar' AND toHour(time) = 11) / 1000, 1) AS mean_noon_gw,
       round(100 * sumIf(value, series = 'solar') / sumIf(value, series = 'load'), 1) AS pct_of_annual_load
FROM energy_charts
WHERE country = 'de' AND series IN ('solar', 'load')
GROUP BY year
ORDER BY year;
