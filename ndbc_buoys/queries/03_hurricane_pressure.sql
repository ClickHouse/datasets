-- The lowest air pressures a buoy has measured: the signature of a hurricane passing overhead.
SELECT o.time, o.station, s.name, round(o.pressure, 1) AS pressure_hpa,
       round(o.wind_speed, 1) AS wind_ms, round(o.wave_height, 1) AS wave_m
FROM ndbc_observations AS o
JOIN ndbc_stations AS s ON o.station = s.station
WHERE o.pressure IS NOT NULL AND o.pressure > 800
ORDER BY o.pressure ASC
LIMIT 1000;
