-- The extremes each station has recorded, for the fields with a long enough record to mean
-- something. `range` is the spread one airfield has seen - continental interiors swing far
-- more than coasts, and this is the clearest way to see it in the data.
SELECT o.station AS station,
       any(s.name) AS name,
       any(s.state) AS state,
       round(min(o.tmpc), 1) AS coldest_c,
       round(max(o.tmpc), 1) AS hottest_c,
       round(max(o.tmpc) - min(o.tmpc), 1) AS range_c,
       count() AS observations
FROM asos_observations AS o
INNER JOIN asos_stations AS s ON s.station = o.station
WHERE o.tmpc IS NOT NULL
GROUP BY o.station
HAVING observations > 200000
ORDER BY range_c DESC
LIMIT 1000;
