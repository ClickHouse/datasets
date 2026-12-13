-- The highest and the fastest aircraft observed last month (with plausibility filters).
SELECT icao, r AS registration, t AS type, max(altitude) AS max_altitude_ft, max(ground_speed) AS max_speed_kt
FROM planes WHERE date >= today() - 30 AND altitude BETWEEN 0 AND 70000 AND ground_speed BETWEEN 0 AND 2500
GROUP BY icao, r, t ORDER BY max_altitude_ft DESC LIMIT 1000;
