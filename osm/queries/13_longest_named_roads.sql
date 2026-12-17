-- The longest named major roads of the world, summed over all their segments.
SELECT name, highway, round(sum(length_m) / 1000) AS km, uniqExact(way_id) AS ways
FROM osm_road_edges WHERE name != '' AND highway IN ('motorway', 'trunk', 'primary')
GROUP BY name, highway ORDER BY km DESC LIMIT 1000;
