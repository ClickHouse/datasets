-- The line layers. Natural Earth draws rivers as centerlines, so a river is a chain of segments
-- and its length is the sum of the great-circle distances between consecutive vertices.
SELECT name,
       round(sum(arraySum(arrayMap((a, b) -> greatCircleDistance(a.1, a.2, b.1, b.2),
                                   arraySlice(line, 1, length(line) - 1),
                                   arraySlice(line, 2)))) / 1000) AS km
FROM natural_earth
ARRAY JOIN geom.MultiLineString AS line
WHERE scale = '10m' AND layer = 'rivers_lake_centerlines' AND name != '' AND length(line) > 1
GROUP BY name
ORDER BY km DESC
LIMIT 1000;
