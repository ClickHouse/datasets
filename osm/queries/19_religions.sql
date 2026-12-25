-- Places of worship by religion. Christian is blue, Muslim is green, Buddhist is yellow, Hindu is orange, Shinto is
-- red, Taoist is magenta, Jewish is white, and Sikh is cyan.
--
--     clickhouse client --database datasets --queries-file 19_religions.sql > religions.png
--
-- The most frequent religion of a pixel gives the colour, and the number of places gives the brightness. Only the
-- places mapped as a point are here: a church that is drawn as a building is a way, in `osm_ways`. The eastern United
-- States is so dense because its churches were imported from the government's list of geographic names.
WITH 250 AS top,
     pixels AS
     (
         SELECT bitShiftRight(mercator_x, 21) AS px, bitShiftRight(mercator_y, 21) AS py,
                least(1, 0.55 + 0.25 * log10(count())) AS light,
                topK(1)(religion)[1] AS main
         FROM osm_nodes
         WHERE religion IN ('christian', 'muslim', 'buddhist', 'hindu', 'jewish', 'shinto', 'taoist', 'sikh')
           AND bitShiftRight(mercator_y, 21) >= top AND bitShiftRight(mercator_y, 21) < top + 1150
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py - top) AS y,
       toUInt8(light * colour.1) AS r, toUInt8(light * colour.2) AS g, toUInt8(light * colour.3) AS b
FROM
(
    SELECT px, py, light,
           transform(main, ['christian', 'muslim', 'buddhist', 'hindu', 'jewish', 'shinto', 'taoist', 'sikh'],
                     [(80, 130, 255), (40, 210, 90), (255, 200, 40), (255, 110, 30), (255, 255, 255), (255, 60, 90), (230, 70, 230), (0, 220, 230)], (0, 0, 0)) AS colour
    FROM pixels
)
SETTINGS output_format_image_width = 2048, output_format_image_height = 1150
FORMAT PNG;
