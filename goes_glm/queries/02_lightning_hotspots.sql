-- Where does it strike most: 1x1 degree cells with the most flashes in the last 30 days of data.
SELECT floor(lat) AS lat_cell, floor(lon) AS lon_cell, count() AS flashes FROM glm_lightning WHERE timestamp >= (SELECT max(timestamp) FROM glm_lightning) - INTERVAL 30 DAY GROUP BY lat_cell, lon_cell ORDER BY flashes DESC LIMIT 1000;
