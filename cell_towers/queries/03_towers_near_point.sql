-- Towers within 10 km of the Eiffel Tower, by radio type.
SELECT radio, count() AS c, round(avg(range)) AS avg_range_m
FROM cell_towers
WHERE greatCircleDistance(lon, lat, 2.2945, 48.8584) < 10000
GROUP BY radio ORDER BY c DESC;
