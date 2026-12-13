-- Densest 1x1 degree cells of the planet by number of buildings.
SELECT floor(lat) AS lat_cell, floor(lon) AS lon_cell, count() * 10 AS buildings_estimate FROM overture_buildings_sample10 GROUP BY lat_cell, lon_cell ORDER BY buildings_estimate DESC LIMIT 1000;
