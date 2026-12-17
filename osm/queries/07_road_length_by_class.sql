-- Length of the world's road network by highway class, in kilometres (the road graph's segments carry their own length).
SELECT highway, round(sum(length_m) / 1000) AS km, count() AS segments, uniqExact(way_id) AS ways
FROM osm_road_edges GROUP BY highway ORDER BY km DESC;
