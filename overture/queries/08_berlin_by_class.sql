-- Berlin by the kind of building. Apartments are orange, houses are blue, garages and sheds are grey,
-- huts and allotment houses are green, workplaces are magenta, and all the rest is yellow.
--
--     clickhouse client --database datasets --queries-file 08_berlin_by_class.sql > berlin.png
--
-- The apartments fill the middle of the city, and the houses begin outside it. The solid green and grey
-- patches are groups of small huts and sheds. A building without a class is not drawn. When several
-- buildings share a pixel, the most frequent kind gives the colour.
WITH 1024 AS side,
     13.20 AS west, 52.61 AS north, 0.36 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent,
     pixels AS
     (
         SELECT intDiv((mercator_x - x0) * side, extent) AS px, intDiv((mercator_y - y0) * side, extent) AS py,
                topK(1)(multiIf(
                    class IN ('apartments', 'residential', 'dormitory'), (255, 140, 40),
                    class IN ('house', 'detached', 'semidetached_house', 'terrace', 'bungalow'), (70, 140, 255),
                    class IN ('allotment_house', 'hut', 'cabin'), (60, 210, 90),
                    class IN ('garage', 'garages', 'shed', 'carport', 'roof', 'outbuilding', 'service'), (110, 110, 120),
                    class IN ('commercial', 'industrial', 'retail', 'office', 'warehouse', 'manufacture', 'hotel'), (235, 60, 200),
                    (255, 235, 90)))[1] AS colour
         FROM overture_buildings
         WHERE mercator_x >= x0 AND mercator_x < x0 + extent
           AND mercator_y >= y0 AND mercator_y < y0 + extent
           AND class != ''
         GROUP BY px, py
     )
SELECT toUInt16(px) AS x, toUInt16(py) AS y,
       toUInt8(colour.1) AS r, toUInt8(colour.2) AS g, toUInt8(colour.3) AS b
FROM pixels
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
