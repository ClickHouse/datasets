-- Busiest 0.1 degree cells (about 10 km) by distinct vessels in the last loaded month.
SELECT round(lat, 1) AS lat_cell, round(lon, 1) AS lon_cell, uniq(mmsi) AS vessels, count() AS messages FROM ais_positions WHERE timestamp >= (SELECT max(timestamp) - INTERVAL 30 DAY FROM ais_positions) GROUP BY lat_cell, lon_cell ORDER BY vessels DESC LIMIT 1000;
