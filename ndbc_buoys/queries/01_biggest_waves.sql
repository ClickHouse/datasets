-- The largest significant wave heights ever recorded by a buoy, and where.
SELECT o.station, s.name, round(o.wave_height, 1) AS wave_height_m, o.time, round(o.wind_speed, 1) AS wind_ms
FROM ndbc_observations AS o
JOIN ndbc_stations AS s ON o.station = s.station
WHERE o.wave_height IS NOT NULL
ORDER BY o.wave_height DESC
LIMIT 1000;
