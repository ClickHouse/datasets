-- How full LIRR trains leaving Penn Station are, by hour of departure. Passengers per seat on weekdays over the last 90 days measured, from the cars' load-weigh sensors.
SELECT
    toHour(scheduled_time) AS hour,
    count() AS trains,
    round(avg(total_passengers)) AS avg_passengers,
    round(avg(train_occupancy), 2) AS passengers_per_seat,
    round(quantile(0.9)(train_occupancy), 2) AS p90,
    bar(passengers_per_seat, 0, 1, 40) AS bar
FROM mta_lirr_occupancy
WHERE trip_origin_station = 'NYK' AND stop_code = 'NYK'
  AND missing_load_data = 0
  AND toDayOfWeek(service_date) <= 5
  AND service_date >= (SELECT max(service_date) FROM mta_lirr_occupancy) - 90
GROUP BY hour
ORDER BY hour;
