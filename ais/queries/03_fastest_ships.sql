-- The fastest vessels (sustained speed over ground, at least 100 messages above 30 knots).
SELECT mmsi, any(vessel_name) AS name, count() AS fast_messages, round(max(sog), 1) AS max_knots FROM ais_positions WHERE sog > 30 AND sog < 60 GROUP BY mmsi HAVING fast_messages > 100 ORDER BY max_knots DESC LIMIT 20;
