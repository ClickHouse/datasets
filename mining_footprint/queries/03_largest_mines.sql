-- The largest single mining polygons in the 2022 map, and where they are.
SELECT country, round(area_km2, 1) AS km2, round(lat, 3) AS lat, round(lon, 3) AS lon,
       length(geom[1][1]) AS vertices
FROM mining_polygons
WHERE source = 'maus_v2'
ORDER BY area_km2 DESC
LIMIT 1000;
