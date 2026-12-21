-- Building outlines by type: a building is a closed way, its first node repeated at the end.
SELECT building, count() AS buildings, round(avg(length(nodes) - 1), 1) AS avg_corners
FROM osm_ways WHERE building != '' GROUP BY building ORDER BY buildings DESC LIMIT 1000;
