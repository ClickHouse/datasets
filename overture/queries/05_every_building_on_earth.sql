-- Every building on Earth, drawn as a map of the world. Nothing but buildings is drawn: no
-- coastline, no borders, no roads.
--
--     clickhouse client --database datasets --queries-file 05_every_building_on_earth.sql > world.png
--
-- `mercator_x` and `mercator_y` cover the whole square of the Web Mercator projection in 32 bits, so
-- a shift by 21 bits leaves a pixel of a map 2048 pixels wide. The canvas is the part of that map
-- between 75 degrees north and 56 degrees south. The 10% sample is enough here, because a pixel of
-- a city holds thousands of buildings. The colour is the logarithm of the count.
WITH 369 AS top,                                 -- the row of the 2048 x 2048 map where the canvas starts
     pixels AS
     (
         SELECT bitShiftRight(mercator_x, 21) AS px, bitShiftRight(mercator_y, 21) AS py,
                least(1, log2(1 + count()) / 14) AS level
         FROM overture_buildings_sample10
         GROUP BY px, py
         HAVING py >= top AND py < top + 1024
     )
SELECT toUInt16(px) AS x, toUInt16(py - top) AS y,
       toUInt8(255 * least(1, 0.10 + level * 1.5)) AS r,
       toUInt8(255 * least(1, 0.05 + pow(level, 2) * 1.3)) AS g,
       toUInt8(255 * least(1, 0.18 + 0.35 * sin(level * pi()) + pow(level, 4))) AS b
FROM pixels
SETTINGS output_format_image_width = 2048, output_format_image_height = 1024
FORMAT PNG;
