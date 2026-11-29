-- Which mining polygons contain a point: here the Bingham Canyon copper mine in Utah, as each map draws it.
SELECT source, feature_id, country, round(area_km2, 2) AS km2,
       round(areaSpherical(geom) * 40589732.5, 2) AS km2_recomputed
FROM mining_polygons
WHERE lon BETWEEN -113 AND -111 AND lat BETWEEN 40 AND 41
  AND arrayExists(poly -> pointInPolygon((-112.150, 40.523), poly), geom)
ORDER BY source;
