-- The whole of OpenStreetMap in one picture: every node, drawn as a map of the world. There is no map underneath,
-- because the nodes are the map.
--
--     clickhouse client --database datasets --queries-file 14_every_node.sql > world.png
--
-- `mercator_x` and `mercator_y` cover the whole square of the Web Mercator projection in 32 bits, so a shift by 21
-- bits leaves a pixel of a map 2048 pixels wide. The canvas is the part of it that starts at the row `top`. Blue is
-- full at 20 thousand nodes in a pixel, green at 300 thousand and red at a million, so the busiest places are white.
WITH 250 AS top
SELECT toUInt16(bitShiftRight(mercator_x, 21)) AS x,
       toUInt16(bitShiftRight(mercator_y, 21) - top) AS y,
       toUInt8(255 * pow(least(1, count() / 1000000), 1/2)) AS r,
       toUInt8(255 * pow(least(1, count() / 300000), 1/3)) AS g,
       toUInt8(255 * pow(least(1, count() / 20000), 1/4)) AS b
FROM osm_nodes
WHERE bitShiftRight(mercator_y, 21) >= top AND bitShiftRight(mercator_y, 21) < top + 1150
GROUP BY x, y
SETTINGS output_format_image_width = 2048, output_format_image_height = 1150
FORMAT PNG;
