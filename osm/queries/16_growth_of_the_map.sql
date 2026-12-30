-- Twenty years of mapping, one frame per year from 2007 to 2026, as an animated PNG. The nodes added in the year are
-- orange, and the earlier ones are blue. The bar at the bottom is the time.
--
--     clickhouse client --database datasets --queries-file 16_growth_of_the_map.sql > growth.png
--
-- The timestamp of a node is its last edit and not its creation, but the ids are given out in order. So the largest
-- id among the nodes that were created in a year and never edited is the end of that year, and `lasts` has these ends.
-- Only the nodes that still exist are counted. The query reads the 10% sample. `countResample` counts the nodes of
-- every year into an array, and a row with a column `t` belongs to the frame that starts at that time, in units of
-- 1/60 of a second.
WITH 720 AS width, 400 AS height, 88 AS top, 2007 AS first, 20 AS years,
     (SELECT groupArray(last) FROM (SELECT max(id) AS last FROM osm_nodes_sample100 WHERE version = 1 AND toYear(timestamp) BETWEEN first AND first + years - 2 GROUP BY toYear(timestamp) ORDER BY last)) AS lasts,
     pixels AS
     (
         SELECT bitShiftRight(mercator_x * width, 32) AS px, bitShiftRight(mercator_y * width, 32) - top AS py,
                countResample(0, 20, 1)(arrayCount(last -> id > last, lasts)) AS added
         FROM osm_nodes_sample10
         WHERE bitShiftRight(mercator_y * width, 32) >= top AND bitShiftRight(mercator_y * width, 32) < top + height - 4
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py) AS y, toUInt32((frame - 1) * 40) AS t,
       toUInt8(light * (50 + 205 * new)) AS r,
       toUInt8(light * (120 + 40 * new)) AS g,
       toUInt8(light * (255 - 225 * new)) AS b
FROM
(
    SELECT px, py, frame,
           round(pow(least(1, total / 10000), 1/4) * 16) / 16 AS light,
           round(sqrt(this_year / total) * 8) / 8 AS new
    FROM pixels
    ARRAY JOIN added AS this_year, arrayCumSum(added) AS total, arrayEnumerate(added) AS frame
    WHERE total > 0
)
UNION ALL
SELECT toUInt16(bar) AS x, toUInt16(height - 4 + dy) AS y, toUInt32((frame - 1) * 40) AS t,
       200::UInt8 AS r, 200::UInt8 AS g, 200::UInt8 AS b
FROM (SELECT number + 1 AS frame FROM numbers(years))
ARRAY JOIN range(intDiv(frame * width, years)) AS bar
ARRAY JOIN range(4) AS dy
SETTINGS output_format_image_width = 720, output_format_image_height = 400
FORMAT PNG;
