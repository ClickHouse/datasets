-- The skyline of Manhattan in three dimensions, seen from above the Hudson. Every building is a column
-- of its own height at its own place.
--
--     clickhouse client --database datasets --queries-file 07_manhattan_skyline.sql > skyline.png
--
-- The island is turned by 29 degrees, the angle of its street grid, so that its length runs along the
-- canvas: the Battery is on the right, and Central Park is the gap on the left. The shore behind is
-- Queens and Brooklyn. The table has the centre of a building and not its outline, so the width of a
-- column is a guess from its height. Heights are drawn at twice their scale. `argMax` by the distance
-- towards the viewer leaves the nearest building in each pixel.
WITH 2048 AS width, 512 AS canvas,
     radians(29) AS turn, 5.9 AS metres,         -- metres per pixel
     buildings AS
     (
         SELECT height AS h,
                (lon + 73.9760) * 111320 * cos(radians(40.76)) AS east, (lat - 40.7600) * 110950 AS north,
                east * sin(turn) + north * cos(turn) AS along,       -- metres towards Harlem
                east * cos(turn) - north * sin(turn) AS across       -- metres towards the East River
         FROM overture_buildings
         WHERE lat BETWEEN 40.69 AND 40.83 AND lon BETWEEN -74.03 AND -73.90 AND height > 0
     ),
     columns AS
     (
         SELECT h, across,
                toInt32(700 - along / metres) AS cx,
                toInt32(canvas - 30 - (across + 2100) * 0.45 / metres) AS base,
                toInt32(1 + least(4, h / 45)) AS half,
                toInt32(greatest(1, 2 * h / metres)) AS tall
         FROM buildings
         WHERE across BETWEEN -2100 AND 1900
     ),
     pixels AS
     (
         SELECT cx + dx AS px, base - dy AS py,
                argMax((h, dy / tall, dx = half OR dx = half - 1, dy = tall), -across) AS top
         FROM columns
         ARRAY JOIN range(-half, half + 1) AS dx
         ARRAY JOIN range(0, tall + 1) AS dy
         GROUP BY px, py
         HAVING px BETWEEN 0 AND width - 1 AND py BETWEEN 0 AND canvas - 1
     )
SELECT toUInt16(px) AS x, toUInt16(py) AS y,
       toUInt8(255 * light * (0.25 + 0.75 * level)) AS r,
       toUInt8(255 * light * (0.38 + 0.42 * level)) AS g,
       toUInt8(255 * light * (0.60 - 0.30 * level)) AS b
FROM
(
    SELECT px, py, least(1, top.1 / 250) AS level,
           if(top.4, 1, (0.45 + 0.5 * top.2) * if(top.3, 0.6, 1)) AS light
    FROM pixels
)
SETTINGS output_format_image_width = 2048, output_format_image_height = 512
FORMAT PNG;
