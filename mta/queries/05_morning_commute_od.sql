-- The most travelled subway journeys of a weekday morning. Estimated riders per origin and destination from 7 to 10 am, on an average weekday of the latest month estimated.
SELECT
    origin_station_complex_name AS origin,
    destination_station_complex_name AS destination,
    round(sum(estimated_average_ridership) / 5) AS riders_per_morning,
    bar(riders_per_morning, 0, 6000, 40) AS bar
FROM mta_subway_od_ridership
WHERE toStartOfMonth(timestamp) = (SELECT max(toStartOfMonth(timestamp)) FROM mta_subway_od_ridership)
  AND hour_of_day BETWEEN 7 AND 9
  AND day_of_week NOT IN ('Saturday', 'Sunday')
GROUP BY origin, destination
ORDER BY riders_per_morning DESC
LIMIT 1000;
