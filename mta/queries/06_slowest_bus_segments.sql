-- The slowest stretches of bus route in New York. Average speed between consecutive timepoints on weekdays from 4 to 7 pm in the latest month, where at least 200 buses ran.
SELECT
    route_id,
    direction,
    timepoint_stop_name || ' → ' || next_timepoint_stop_name AS segment,
    round(sum(road_distance * bus_trip_count) / sum(average_travel_time / 60 * bus_trip_count), 1) AS mph,
    sum(bus_trip_count) AS buses
FROM mta_bus_segment_speeds
WHERE toStartOfMonth(timestamp) = (SELECT max(toStartOfMonth(timestamp)) FROM mta_bus_segment_speeds)
  AND hour_of_day BETWEEN 16 AND 18
  AND day_of_week NOT IN ('Saturday', 'Sunday')
  AND road_distance > 0.1
GROUP BY route_id, direction, segment
HAVING buses >= 200
ORDER BY mph
LIMIT 1000;
