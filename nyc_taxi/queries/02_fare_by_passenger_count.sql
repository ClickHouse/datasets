-- Q2: average total amount by passenger count.
SELECT passenger_count, avg(total_amount) FROM nyc_taxi_trips GROUP BY passenger_count ORDER BY passenger_count;
