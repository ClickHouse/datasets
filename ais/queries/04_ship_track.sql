-- The track of one vessel over a day.
SELECT timestamp, lat, lon, sog, cog, nav_status FROM ais_positions WHERE mmsi = (SELECT mmsi FROM ais_positions WHERE vessel_type BETWEEN 70 AND 79 ORDER BY timestamp DESC LIMIT 1) ORDER BY timestamp DESC LIMIT 1000;
