-- When is British electricity cleanest? The answer has changed: it used to be the middle of the
-- night, when coal and nuclear ran and nothing else did. It is now the middle of a windy
-- afternoon.
SELECT toHour(time) * 2 + intDiv(toMinute(time), 30) AS half_hour,
       round(avgIf(value, toYear(time) = 2013)) AS g_co2_2013,
       round(avgIf(value, toYear(time) = 2024)) AS g_co2_2024
FROM neso_generation_mix
WHERE series = 'CARBON_INTENSITY'
GROUP BY half_hour
ORDER BY half_hour
FORMAT Chart;
