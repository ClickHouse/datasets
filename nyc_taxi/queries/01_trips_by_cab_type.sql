-- Q1 of the classic benchmark: trips by cab type (historical table).
SELECT cab_type, count(*) FROM nyc_taxi_trips GROUP BY cab_type;
