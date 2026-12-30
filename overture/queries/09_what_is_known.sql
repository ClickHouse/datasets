-- Where the buildings have attributes, and where they are only outlines. Red is the share of buildings
-- with a height, green is the share with a class, and blue is the share with neither.
--
--     clickhouse client --database datasets --queries-file 09_what_is_known.sql > known.png
--
-- Overture joins several sources. A building traced by a person in OpenStreetMap often has a class, and
-- one found by a model in a satellite image has none. Yellow is where both attributes are present.
-- The brightness is the logarithm of the number of buildings, from the 10% sample.
WITH 369 AS top,                                 -- the row of the 2048 x 2048 map where the canvas starts
     pixels AS
     (
         SELECT bitShiftRight(mercator_x, 21) AS px, bitShiftRight(mercator_y, 21) AS py,
                least(1, 0.3 + log2(1 + count()) / 10) AS light,
                avg(height > 0) AS with_height,
                avg(class != '') AS with_class,
                avg(height <= 0 AND class = '') AS with_neither
         FROM overture_buildings_sample10
         GROUP BY px, py
         HAVING py >= top AND py < top + 1024
     )
SELECT toUInt16(px) AS x, toUInt16(py - top) AS y,
       toUInt8(255 * light * sqrt(with_height)) AS r,
       toUInt8(255 * light * (0.9 * sqrt(with_class) * (1 - 0.3 * with_neither) + 0.1 * with_neither)) AS g,
       toUInt8(255 * light * 0.8 * with_neither) AS b
FROM pixels
SETTINGS output_format_image_width = 2048, output_format_image_height = 1024
FORMAT PNG;
