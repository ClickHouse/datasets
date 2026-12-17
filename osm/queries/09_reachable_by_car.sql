-- How much of central Paris can be reached from Place de la Concorde by car within 30 road segments, following one-way restrictions. A breadth-first walk over the road graph with a recursive CTE.
WITH RECURSIVE
    edges AS
    (
        SELECT from_node AS a, to_node AS b FROM osm_road_edges
        WHERE from_lat BETWEEN 48.84 AND 48.88 AND from_lon BETWEEN 2.29 AND 2.36
          AND highway IN ('motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'service',
                          'motorway_link', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link')
          AND oneway != '-1'
        UNION ALL
        SELECT to_node, from_node FROM osm_road_edges
        WHERE from_lat BETWEEN 48.84 AND 48.88 AND from_lon BETWEEN 2.29 AND 2.36
          AND highway IN ('trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'service',
                          'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link')
          AND oneway NOT IN ('yes', 'true', '1') AND junction != 'roundabout'
    ),
    walk AS
    (
        SELECT (SELECT from_node FROM osm_road_edges WHERE name = 'Place de la Concorde' AND from_lat BETWEEN 48.86 AND 48.87 AND from_lon BETWEEN 2.31 AND 2.33 LIMIT 1) AS node, 0 AS hops
        UNION ALL
        SELECT DISTINCT edges.b, walk.hops + 1 FROM walk JOIN edges ON edges.a = walk.node WHERE walk.hops < 30
    )
SELECT hops, uniqExact(node) AS nodes_first_reached_by FROM (SELECT node, min(hops) AS hops FROM walk GROUP BY node) GROUP BY hops ORDER BY hops;
