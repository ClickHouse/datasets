-- How fresh the map is: the average time of the last edit of the nodes in every pixel. Blue was last touched around
-- 2010, orange around 2020, and yellow in the last few years.
--
--     clickhouse client --database datasets --queries-file 15_freshness.sql > freshness.png
--
-- The brightness is the number of nodes, and the colour is their age. Large areas of one colour are imports: the
-- roads of the United States came from the TIGER files of the Census Bureau in 2007 and 2008, and the places where nobody
-- has corrected them since are still blue.
WITH 250 AS top,
     pixels AS
     (
         SELECT bitShiftRight(mercator_x, 21) AS px, bitShiftRight(mercator_y, 21) AS py,
                pow(least(1, count() / 10000), 1/5) AS light,
                least(1, greatest(0, (avg(toUnixTimestamp(timestamp)) - toUnixTimestamp('2010-01-01 00:00:00')) / (toUnixTimestamp('2026-01-01 00:00:00') - toUnixTimestamp('2010-01-01 00:00:00')))) AS age
         FROM osm_nodes
         WHERE bitShiftRight(mercator_y, 21) >= top AND bitShiftRight(mercator_y, 21) < top + 1150
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py - top) AS y,
       toUInt8(255 * light * least(1, 2 * age)) AS r,
       toUInt8(255 * light * (0.25 + 0.6 * age * age)) AS g,
       toUInt8(255 * light * greatest(0.1, 1 - 1.4 * age)) AS b
FROM pixels
SETTINGS output_format_image_width = 2048, output_format_image_height = 1150
FORMAT PNG;
