-- Q4: trips by passenger count, year and rounded distance.
SELECT passenger_count, toYear(pickup_date) AS year, round(trip_distance) AS distance, count(*)
FROM nyc_taxi_trips GROUP BY passenger_count, year, distance ORDER BY year, count(*) DESC LIMIT 1000;
