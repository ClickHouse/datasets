-- Yellow taxi trips from JFK by destination borough and their average fare in the last available year.
SELECT z.borough, count() AS trips, round(avg(total_amount), 2) AS avg_total, round(avg(tip_amount / nullIf(fare_amount, 0)) * 100, 1) AS avg_tip_percent
FROM nyc_taxi_yellow AS t JOIN nyc_taxi_zones AS z ON t.do_location_id = z.location_id
WHERE pu_location_id = 132 AND pickup_datetime >= (SELECT max(pickup_datetime) - INTERVAL 1 YEAR FROM nyc_taxi_yellow)
GROUP BY z.borough ORDER BY trips DESC;
