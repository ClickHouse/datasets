-- The fastest vessels: sustained speed over ground, at least 100 reports above 30 knots.
--
-- Names live in a separate table because a ship broadcasts its name over and over and can change
-- it, so `ais_vessel_names` is a history. Take the latest name per mmsi with argMax rather than
-- joining row to row - there are 3.5 billion name reports against 18.6 billion positions.
WITH names AS (
    SELECT mmsi, argMax(name, timestamp) AS name
    FROM ais_vessel_names
    GROUP BY mmsi
)
SELECT p.mmsi AS mmsi,
       ifNull(n.name, '') AS name,
       count() AS fast_reports,
       round(max(p.sog), 1) AS max_knots
FROM ais_positions AS p
LEFT JOIN names AS n ON n.mmsi = toUInt32(p.mmsi)
WHERE p.sog > 30 AND p.sog < 60
GROUP BY mmsi, name
HAVING fast_reports > 100
ORDER BY max_knots DESC
LIMIT 1000;
