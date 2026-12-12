-- Scheduled subway trains per hour on each line through Times Sq-42 St. Northbound and southbound departures on the latest weekday in the timetables.
SELECT
    toHour(departure_time) AS hour,
    line,
    countIf(direction = 'N') AS northbound,
    countIf(direction = 'S') AS southbound
FROM mta_subway_schedules
WHERE service_date = (SELECT max(service_date) FROM mta_subway_schedules WHERE toDayOfWeek(service_date) = 3)
  AND gtfs_stop_id IN (SELECT gtfs_stop_id FROM mta_subway_stations WHERE stop_name = 'Times Sq-42 St')
  AND departure_time IS NOT NULL
  AND revenue_service = '1'
GROUP BY hour, line
ORDER BY hour, line
FORMAT Chart
SETTINGS chart_y = 'northbound', chart_series = 'line';
