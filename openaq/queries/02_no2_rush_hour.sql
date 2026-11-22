-- The daily cycle of NO2 in local time, weekdays against weekends: traffic in two peaks, and the
-- weekend without the morning one. utc_offset turns the UTC timestamp back into the clock the
-- city was living by, daylight saving included.
SELECT toHour(datetime + INTERVAL utc_offset MINUTE) AS local_hour,
       round(avgIf(value, toDayOfWeek(datetime + INTERVAL utc_offset MINUTE) <= 5), 1) AS weekday,
       round(avgIf(value, toDayOfWeek(datetime + INTERVAL utc_offset MINUTE) >= 6), 1) AS weekend
FROM openaq_measurements
WHERE parameter = 'no2' AND units = 'µg/m³' AND datetime >= now() - INTERVAL 1 YEAR AND value BETWEEN 0 AND 1000
GROUP BY local_hour ORDER BY local_hour;
