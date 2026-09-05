-- Every street tree of Paris (bounding box + tag filter).
SELECT count(), any(tags) FROM osm_nodes WHERE natural = 'tree' AND lat BETWEEN 48.81 AND 48.91 AND lon BETWEEN 2.22 AND 2.47;
