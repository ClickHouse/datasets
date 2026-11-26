-- Trips scheduled on the second Wednesday of October each year, by mode: the weekly calendar plus the
-- added and removed dates, every table cut to the schedule in effect on that day.
WITH days AS (SELECT makeDate(y, 10, 1) + 7 + ((3 - toDayOfWeek(makeDate(y, 10, 1)) + 7) % 7) AS d FROM (SELECT arrayJoin(range(2009, toYear(today()) + 1)) AS y) WHERE d <= today()),
services AS (
    SELECT d, service_id FROM mbta_gtfs_calendar, days
    WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND start_date <= d AND end_date >= d AND wednesday = 1
    UNION DISTINCT
    SELECT d, service_id FROM mbta_gtfs_calendar_dates, days
    WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND date = d AND exception_type = 1
    EXCEPT
    SELECT d, service_id FROM mbta_gtfs_calendar_dates, days
    WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND date = d AND exception_type = 2
),
routes AS (
    SELECT d, route_id, any(route_type) AS route_type FROM mbta_gtfs_routes, days
    WHERE gtfs_active_date <= d AND gtfs_end_date >= d GROUP BY d, route_id
)
SELECT d AS day,
    countIf(route_type IN (0, 1)) AS subway_and_light_rail,
    countIf(route_type = 2) AS commuter_rail,
    countIf(route_type = 3) AS bus,
    countIf(route_type = 4) AS ferry
FROM (SELECT d, trip_id, route_id, service_id FROM mbta_gtfs_trips, days WHERE gtfs_active_date <= d AND gtfs_end_date >= d) AS t
INNER JOIN services AS s ON s.d = t.d AND s.service_id = t.service_id
INNER JOIN routes AS r ON r.d = t.d AND r.route_id = t.route_id
GROUP BY day ORDER BY day;
