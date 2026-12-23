-- Where Americans live, drawn by the server as a PNG, from the boundaries alone.
--
--     clickhouse client --database datasets --queries-file 06_heatmap.sql > heatmap.png
--
-- There is no population in this table, and the map shows it anyway. A ZIP Code is a workload
-- for a post office, so it covers a few blocks of a city or a few thousand square kilometres of
-- desert. Colouring every area by its land, the smaller the brighter, on a logarithmic scale
-- from 3,000 km2 (darkest red) to 3 km2 (white), draws the cities, and the roads between them.
-- Black is no ZCTA at all: water, and land with too few addresses to be given one.
--
-- The areas are filled, not plotted as points, by the scanline method. Each boundary segment is
-- intersected with the middle of every pixel row it crosses; along one row, the crossings of
-- one area, sorted, are where it begins and ends, in turn. Holes and separate pieces need no
-- special treatment, because their rings only add more crossings to the same list.
--
-- The projection is the Albers equal-area conic that the Census Bureau uses for the lower 48
-- states, so an area's size on the picture is its size on the ground.
WITH 1200 AS w, 760 AS h, 1590 AS zoom,
     radians(29.5) AS south, radians(45.5) AS north, radians(37.8) AS middle,
     (sin(south) + sin(north)) / 2 AS n,
     pow(cos(south), 2) + 2 * n * sin(south) AS c,
     sqrt(c - 2 * n * sin(middle)) / n AS rho0,
     segments AS
     (
         SELECT zcta, land_m2, segment.1 AS x1, segment.2 AS y1, segment.3 AS x2, segment.4 AS y2
         FROM
         (
             SELECT zcta, land_m2,
                    arrayMap(p -> (sqrt(c - 2 * n * sin(radians(p.2))) / n, n * radians(p.1 + 96)), ring) AS polar,
                    arrayMap(p -> w / 2 + zoom * p.1 * sin(p.2), polar) AS xs,
                    arrayMap(p -> h / 2 + 16 - zoom * (rho0 - p.1 * cos(p.2)), polar) AS ys
             FROM
             (
                 -- A MultiPolygon is an array of polygons, and a polygon is an array of rings.
                 SELECT zcta, land_m2, arrayJoin(arrayJoin(geom)) AS ring
                 FROM zcta
                 WHERE vintage = (SELECT max(vintage) FROM zcta)
                   AND lon BETWEEN -125 AND -66 AND lat BETWEEN 24 AND 50
             )
         )
         -- Most segments are far shorter than a pixel and cross no row's middle: drop them early.
         ARRAY JOIN arrayFilter(s -> round(s.2) != round(s.4),
             arrayZip(arrayPopBack(xs), arrayPopBack(ys), arrayPopFront(xs), arrayPopFront(ys))) AS segment
     ),
     rows AS
     (
         SELECT zcta, any(land_m2) AS land, y,
                arraySort(groupArray(x1 + (x2 - x1) * (y + 0.5 - y1) / (y2 - y1))) AS crossings
         FROM segments
         ARRAY JOIN range(toUInt32(greatest(0, ceil(least(y1, y2) - 0.5))),
                          toUInt32(greatest(0, ceil(greatest(y1, y2) - 0.5)))) AS y
         GROUP BY zcta, y
     ),
     pixels AS
     (
         SELECT x, y, 0.08 + 0.92 * least(1, greatest(0, log10(3e9 / greatest(land, 1)) / 3)) AS v
         FROM rows
         ARRAY JOIN arrayFlatten(arrayMap(
             i -> range(toUInt32(greatest(0, ceil(crossings[2 * i - 1] - 0.5))),
                        toUInt32(greatest(0, ceil(crossings[2 * i] - 0.5)))),
             range(1, intDiv(length(crossings), 2) + 1))) AS x
     )
SELECT x, y,
       toUInt8(255 * least(1, v * 2.2)) AS r,
       toUInt8(255 * least(1, greatest(0, v * 2.2 - 0.55))) AS g,
       toUInt8(255 * least(1, greatest(0, v * 2.2 - 1.30))) AS b
FROM pixels
SETTINGS output_format_image_width = 1200, output_format_image_height = 760
FORMAT PNG;
