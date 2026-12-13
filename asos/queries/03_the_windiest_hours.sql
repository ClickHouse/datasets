-- The strongest gusts in the archive, and where they were measured.
--
-- Knots: 100 kt is 185 km/h. The top of this list is hurricanes and derechos reading at
-- airfields that stayed powered, which is why the list is shorter than the storms were.
SELECT o.valid AS observed,
       o.station AS station,
       any(s.name) AS name,
       any(s.state) AS state,
       max(o.gust) AS gust_kt,
       round(max(o.gust) * 1.852) AS gust_kmh,
       any(o.mslp) AS sea_level_pressure_mb
FROM asos_observations AS o
INNER JOIN asos_stations AS s ON s.station = o.station
WHERE o.gust IS NOT NULL AND o.gust < 250
GROUP BY o.valid, o.station
ORDER BY gust_kt DESC
LIMIT 1000;
