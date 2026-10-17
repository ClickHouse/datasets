-- The shape of a London day, half hour by half hour, as 5,567 households actually lived it.
-- The overnight trough, the breakfast shoulder, and the evening peak that the entire British
-- generation fleet is built to meet.
SELECT toHour(time) * 2 + intDiv(toMinute(time), 30) AS half_hour,
       formatDateTime(time, '%H:%M') AS clock,
       round(avg(kwh), 4) AS mean_kwh,
       round(quantile(0.5)(kwh), 4) AS median_kwh,
       round(quantile(0.95)(kwh), 4) AS p95_kwh
FROM london_smart_meters
WHERE kwh IS NOT NULL
GROUP BY half_hour, clock
ORDER BY half_hour;
