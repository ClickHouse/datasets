-- The three maps side by side: how many polygons, how much land, and how big a typical polygon is.
-- Tang & Werner trace each pit and dump separately; Maus draws one outline round a whole site.
SELECT source,
       count() AS polygons,
       round(sum(area_km2)) AS total_km2,
       round(median(area_km2) * 100, 2) AS median_hectares,
       round(max(area_km2), 1) AS largest_km2
FROM mining_polygons
GROUP BY source
ORDER BY source;
