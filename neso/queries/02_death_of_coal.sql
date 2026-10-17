-- Coal supplied 45% of British electricity in the half hour this dataset starts. The last coal
-- station closed on 30 September 2024. This is that decade, by year.
SELECT toYear(time) AS year,
       round(avgIf(value, series = 'COAL') / 1000, 2) AS coal_gw,
       round(avgIf(value, series = 'GAS') / 1000, 2) AS gas_gw,
       round(avgIf(value, series = 'WIND') / 1000, 2) AS wind_gw,
       round(avgIf(value, series = 'SOLAR') / 1000, 2) AS solar_gw,
       round(avgIf(value, series = 'CARBON_INTENSITY')) AS g_co2_per_kwh
FROM neso_generation_mix
WHERE series IN ('COAL', 'GAS', 'WIND', 'SOLAR', 'CARBON_INTENSITY')
GROUP BY year
ORDER BY year;
