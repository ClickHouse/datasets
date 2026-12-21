-- The shape of the road graph of Paris: how many vertices are dead ends (degree 1), points along a road (degree 2) and junctions (3 or more), counting the drivable network only.
WITH (lon) -> toUInt32(0xFFFFFFFF * ((lon + 180) / 360)) AS mx,
     (lat) -> toUInt32(0xFFFFFFFF * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi())) AS my
SELECT degree, count() AS vertices
FROM
(
    SELECT node, uniqExact(neighbour) AS degree
    FROM
    (
        SELECT arrayJoin([(from_node, to_node), (to_node, from_node)]) AS e, e.1 AS node, e.2 AS neighbour
        FROM osm_road_edges
        WHERE mercator_x BETWEEN mx(2.22) AND mx(2.47) AND mercator_y BETWEEN my(48.91) AND my(48.81)
          AND highway IN ('motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street',
                          'motorway_link', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link')
    )
    GROUP BY node
)
GROUP BY degree ORDER BY degree;
