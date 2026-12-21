-- The street names with the most road length in and around Germany. German motorways carry a ref (A 7) rather than a name, so this is the realm of Hauptstraße, Bahnhofstraße and Dorfstraße.
WITH (lon) -> toUInt32(0xFFFFFFFF * ((lon + 180) / 360)) AS mx,
     (lat) -> toUInt32(0xFFFFFFFF * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi())) AS my
SELECT name, round(sum(length_m) / 1000) AS km, uniqExact(way_id) AS ways
FROM osm_road_edges
WHERE mercator_x BETWEEN mx(5.8) AND mx(15.1) AND mercator_y BETWEEN my(55.1) AND my(47.2) AND name != ''
GROUP BY name ORDER BY km DESC LIMIT 1000;
