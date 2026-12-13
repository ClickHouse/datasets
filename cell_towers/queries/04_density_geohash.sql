-- The densest 5-character geohash cells (about 5 x 5 km) in the world.
SELECT geohashEncode(lon, lat, 5) AS cell, count() AS towers, any(mcc) AS mcc
FROM cell_towers GROUP BY cell ORDER BY towers DESC LIMIT 1000;
