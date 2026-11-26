-- How a station's name and location changed across every schedule since 2009: Government Center.
SELECT stop_id, stop_name, round(stop_lat, 5) AS lat, round(stop_lon, 5) AS lon, min(gtfs_active_date) AS first_in_effect, max(gtfs_end_date) AS last_in_effect
FROM mbta_gtfs_stops
WHERE stop_name ILIKE '%Government Center%' AND location_type = 1
GROUP BY ALL ORDER BY first_in_effect;
