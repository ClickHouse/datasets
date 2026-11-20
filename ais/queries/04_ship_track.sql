-- The track of a single vessel: the one with the most position reports in the table.
--
-- `mmsi` is not in the sort key - the table is ordered by the Morton curve so that map tiles are
-- cheap - so this reads the mmsi column across the table. That is the trade: spatial queries are
-- fast, per-vessel ones are a scan.
WITH busiest AS (
    SELECT mmsi FROM ais_positions GROUP BY mmsi ORDER BY count() DESC LIMIT 1
)
SELECT timestamp, lat, lon, sog, cog, heading, nav_status
FROM ais_positions
WHERE mmsi = (SELECT mmsi FROM busiest)
ORDER BY timestamp
LIMIT 1000;
