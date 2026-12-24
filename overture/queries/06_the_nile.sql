-- The Nile, drawn by the buildings of Egypt. Neither the river nor the coast is in the data.
--
--     clickhouse client --database datasets --queries-file 06_the_nile.sql > nile.png
--
-- Almost everybody in Egypt lives on the land that the river waters, so the buildings alone show the
-- valley, the Fayum oasis to the west of it, the delta with Cairo at its tip, and the towns along the
-- Suez Canal. The canvas is a square of the Mercator map, about 430 km on a side. The table is ordered
-- by the Morton curve of the two Mercator columns, so the two ranges read only the part of the table
-- around that square.
WITH 1024 AS side,
     29.3 AS west, 31.75 AS north, 4.5 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent,
     pixels AS
     (
         SELECT intDiv((mercator_x - x0) * side, extent) AS px, intDiv((mercator_y - y0) * side, extent) AS py,
                least(1, log2(1 + count()) / 9) AS level
         FROM overture_buildings
         WHERE mercator_x >= x0 AND mercator_x < x0 + extent
           AND mercator_y >= y0 AND mercator_y < y0 + extent
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py) AS y,
       toUInt8(255 * least(1, 0.10 + level * 1.3)) AS r,
       toUInt8(255 * least(1, 0.06 + pow(level, 1.4))) AS g,
       toUInt8(255 * least(1, 0.12 + 0.2 * level + 0.6 * pow(level, 4))) AS b
FROM pixels
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
