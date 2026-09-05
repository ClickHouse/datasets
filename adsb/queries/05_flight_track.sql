-- The track of one aircraft on one day (a specific ICAO hex address).
SELECT time, lat, lon, altitude, ground_speed, track_degrees, aircraft_flight FROM planes WHERE date = today() - 5 AND icao = '4ca7b4' ORDER BY time LIMIT 1000;
