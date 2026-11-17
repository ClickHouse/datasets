-- The three scales are not resolutions of one shape - each is generalised separately, by hand.
-- This is what that buys: the same countries, drawn three ways, with the vertex count that makes
-- a 110m map fast and a 10m map accurate.
--
-- The cast is needed because arrayMap will not take a `Geometry` directly; see
-- 04_which_country_is_this_point_in.sql.
SELECT scale,
       count() AS features,
       sum(arraySum(arrayMap(ring -> length(ring), arrayFlatten(geom::MultiPolygon)))) AS vertices,
       round(avg(arraySum(arrayMap(ring -> length(ring), arrayFlatten(geom::MultiPolygon))))) AS avg_per_feature
FROM natural_earth
WHERE layer = 'admin_0_countries'
GROUP BY scale
ORDER BY vertices;
