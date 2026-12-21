-- Length of Germany's road network by highway class, in kilometres: the road graph's segments carry their own length.
-- The bounding box is turned into the Mercator coordinates the table is sorted by, so only that area is read.
WITH (lon) -> toUInt32(0xFFFFFFFF * ((lon + 180) / 360)) AS mx,
     (lat) -> toUInt32(0xFFFFFFFF * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi())) AS my
SELECT highway, round(sum(length_m) / 1000) AS km, count() AS segments
FROM osm_road_edges
WHERE mercator_x BETWEEN mx(5.8) AND mx(15.1) AND mercator_y BETWEEN my(55.1) AND my(47.2)
GROUP BY highway ORDER BY km DESC;
