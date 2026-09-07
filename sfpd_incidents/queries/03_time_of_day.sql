-- When things happen: hour of day by category, for the four commonest categories.
SELECT toHour(time) AS hour,
       countIf(category ILIKE '%larceny%') AS larceny,
       countIf(category ILIKE '%assault%') AS assault,
       countIf(category ILIKE '%burglary%') AS burglary,
       countIf(category ILIKE '%vehicle%') AS vehicle
FROM sfpd_incidents
GROUP BY hour
ORDER BY hour;
