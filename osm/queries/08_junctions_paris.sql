-- The junctions of Paris where the most roads meet. A node shared by several highway ways is a vertex of the road graph with that many roads through it.
-- The area is given in degrees and turned into the Mercator coordinates the table is sorted by, so only the segments of Paris are read.
WITH (lon) -> toUInt32(0xFFFFFFFF * ((lon + 180) / 360)) AS mx,
     (lat) -> toUInt32(0xFFFFFFFF * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi())) AS my
SELECT node, uniqExact(way_id) AS roads, arraySort(groupUniqArray(name)) AS names, any(lat) AS lat, any(lon) AS lon
FROM
(
    SELECT arrayJoin([(from_node, from_lat, from_lon), (to_node, to_lat, to_lon)]) AS v, v.1 AS node, v.2 AS lat, v.3 AS lon, way_id, name
    FROM osm_road_edges
    WHERE mercator_x BETWEEN mx(2.22) AND mx(2.47) AND mercator_y BETWEEN my(48.91) AND my(48.81)
)
GROUP BY node HAVING roads >= 3 ORDER BY roads DESC LIMIT 1000;
