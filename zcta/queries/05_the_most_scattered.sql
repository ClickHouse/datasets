-- The ZCTAs that are not one piece.
--
-- `geom` is a MultiPolygon, and most areas are a single polygon - the mean is 1.05. The
-- exceptions are coastal and riverine codes chopped up by water, island groups, and places
-- where a neighbouring code encloses a pocket. `length(geom)` is the count of polygons and
-- the inner rings are the holes.
SELECT zcta,
       length(geom) AS polygons,
       arraySum(p -> length(p) - 1, geom) AS holes,
       round(land_m2 / 1e6, 1) AS land_km2,
       round(water_m2 / 1e6, 1) AS water_km2,
       lat, lon
FROM zcta
WHERE vintage = (SELECT max(vintage) FROM zcta)
ORDER BY polygons DESC
LIMIT 20;
