-- The power grid of Europe, drawn from its own towers. Transmission towers are cyan, poles are dark blue, and generators
-- are orange: wind farms in the North Sea, and solar panels on the roofs of Britain.
--
--     clickhouse client --database datasets --queries-file 18_power_grid_map.sql > power.png
--
-- The brightness is the logarithm of the number of objects in a pixel. Poles are mapped in full only in some
-- countries, so the dark blue shows the mappers as much as the grid.
WITH 1024 AS side,
     -12 AS west, 61 AS north, 40 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent
SELECT toUInt16(intDiv((mercator_x - x0) * side, extent)) AS x,
       toUInt16(intDiv((mercator_y - y0) * side, extent)) AS y,
       toUInt8(255 * least(1, 0.6 * log10(1 + 3 * countIf(power = 'generator')))) AS r,
       toUInt8(255 * least(1, 0.45 * log10(1 + 3 * countIf(power = 'tower')) + 0.3 * log10(1 + 3 * countIf(power = 'generator')))) AS g,
       toUInt8(255 * least(1, 0.6 * log10(1 + 3 * countIf(power = 'tower')) + 0.2 * log10(1 + countIf(power = 'pole')))) AS b
FROM osm_nodes
WHERE mercator_x >= x0 AND mercator_x < x0 + extent
  AND mercator_y >= y0 AND mercator_y < y0 + extent
  AND power IN ('tower', 'pole', 'generator')
GROUP BY x, y
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
