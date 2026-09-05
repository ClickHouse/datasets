-- Power infrastructure nodes by country-sized bounding box (Germany).
SELECT power, count() AS c FROM osm_nodes WHERE power != '' AND lat BETWEEN 47.2 AND 55.1 AND lon BETWEEN 5.8 AND 15.1 GROUP BY power ORDER BY c DESC;
