-- The British duck curve, arriving. Embedded solar is invisible to the system operator, so a
-- sunny midday looks to it like demand that evaporated - and the shape of the average summer day
-- has changed completely between 2012, when there was almost no rooftop solar, and now.
--
-- Hours are UTC; British summer time is one hour ahead.
SELECT toHour(time) AS utc_hour,
       round(avgIf(value, toYear(time) = 2012) / 1000, 2) AS gw_2012,
       round(avgIf(value, toYear(time) = 2018) / 1000, 2) AS gw_2018,
       round(avgIf(value, toYear(time) = 2024) / 1000, 2) AS gw_2024
FROM neso_demand
WHERE series = 'ND' AND toMonth(time) IN (5, 6, 7)
GROUP BY utc_hour
ORDER BY utc_hour;
