-- The three scales are not resolutions of one shape - each is generalised separately, by hand.
-- This is what that buys, in vertices: the same countries drawn three ways.
--
--     110m     177 features     10,654 vertices       60 each
--     50m      242              99,613               412
--     10m      258             548,471             2,126
--
-- Fifty-one times the detail from one end to the other, and more features as well: small states
-- and dependencies that 110m leaves out entirely.
--
-- `geom.MultiPolygon` names the shape; see the note in natural_earth.sql for why a cast does not
-- work here. `arrayFlatten` flattens every level, so it yields the points themselves rather than
-- the rings - which makes the vertex count simply its length.
SELECT scale,
       count() AS features,
       sum(length(arrayFlatten(geom.MultiPolygon))) AS vertices,
       round(avg(length(arrayFlatten(geom.MultiPolygon)))) AS avg_per_feature
FROM natural_earth
WHERE layer = 'admin_0_countries'
GROUP BY scale
ORDER BY vertices;
