-- The stations with the most scheduled departures today, counting every platform under the station.
WITH today() AS d,
services AS (
    SELECT service_id FROM mbta_gtfs_calendar
    WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND start_date <= d AND end_date >= d
      AND arrayElement([monday, tuesday, wednesday, thursday, friday, saturday, sunday], toDayOfWeek(d)) = 1
    UNION DISTINCT
    SELECT service_id FROM mbta_gtfs_calendar_dates WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND date = d AND exception_type = 1
    EXCEPT
    SELECT service_id FROM mbta_gtfs_calendar_dates WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND date = d AND exception_type = 2
),
trips AS (SELECT trip_id FROM mbta_gtfs_trips WHERE gtfs_active_date <= d AND gtfs_end_date >= d AND service_id IN services),
stops AS (SELECT stop_id, any(if(parent_station = '', stop_id, parent_station)) AS station FROM mbta_gtfs_stops WHERE gtfs_active_date <= d AND gtfs_end_date >= d GROUP BY stop_id),
names AS (SELECT stop_id AS name_station, any(stop_name) AS name FROM mbta_gtfs_stops WHERE gtfs_active_date <= d AND gtfs_end_date >= d GROUP BY stop_id)
SELECT s.station AS station, any(n.name) AS name, count() AS departures
FROM mbta_gtfs_stop_times AS st
INNER JOIN stops AS s ON s.stop_id = st.stop_id
LEFT JOIN names AS n ON n.name_station = s.station
WHERE st.gtfs_active_date <= d AND st.gtfs_end_date >= d AND st.trip_id IN trips
GROUP BY station ORDER BY departures DESC LIMIT 1000;
