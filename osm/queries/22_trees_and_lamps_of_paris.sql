-- The trees and the street lamps of Paris. Trees are green, lamps are orange, streets with both are yellow, and all the
-- other nodes are dark grey.
--
--     clickhouse client --database datasets --queries-file 22_trees_and_lamps_of_paris.sql > trees.png
--
-- The green lines are the avenues and the boulevards. The lamps stop at sharp borders, because they were
-- mapped district by district, and a dark street here has no lamps in OpenStreetMap rather than no lamps.
WITH 1024 AS side,
     2.20 AS west, 48.935 AS north, 0.30 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent
SELECT toUInt16(intDiv((mercator_x - x0) * side, extent)) AS x,
       toUInt16(intDiv((mercator_y - y0) * side, extent)) AS y,
       toUInt8(least(255, 40 * least(1, count() / 10) + 255 * least(1, countIf(highway = 'street_lamp')))) AS r,
       toUInt8(least(255, 40 * least(1, count() / 10) + 130 * least(1, countIf(highway = 'street_lamp')) + 200 * least(1, countIf(natural = 'tree')))) AS g,
       toUInt8(least(255, 50 * least(1, count() / 10) + 60 * least(1, countIf(natural = 'tree')))) AS b
FROM osm_nodes
WHERE mercator_x >= x0 AND mercator_x < x0 + extent
  AND mercator_y >= y0 AND mercator_y < y0 + extent
GROUP BY x, y
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
