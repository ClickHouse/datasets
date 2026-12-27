-- The roads of Paris by class. Motorways and trunk roads are red, primary and secondary roads are orange, streets are light
-- grey, cycleways are green, and footpaths are blue.
--
--     clickhouse client --database datasets --queries-file 21_roads_of_paris.sql > roads.png
--
-- A segment is drawn as a line, with a point for every pixel along its longer side. Where roads cross, the more
-- important one is on top: the first element of the tuple is the rank, and `max` compares tuples from the first element.
-- Parks and cemeteries are the blue patches, because they have only paths.
WITH 1536 AS side,
     2.20 AS west, 48.935 AS north, 0.30 AS degrees,
     toUInt32(0xFFFFFFFF * (west + 180) / 360) AS x0,
     toUInt32(0xFFFFFFFF * (1/2 - log(tan((north + 90) / 360 * pi())) / 2 / pi())) AS y0,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent,
     (lon) -> 0xFFFFFFFF * (lon + 180) / 360 AS mx,
     (lat) -> 0xFFFFFFFF * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi()) AS my
SELECT x, y, toUInt8(max(colour).2) AS r, toUInt8(max(colour).3) AS g, toUInt8(max(colour).4) AS b
FROM
(
    SELECT toUInt16(ax + (bx - ax) * step / steps) AS x, toUInt16(ay + (by - ay) * step / steps) AS y, colour
    FROM
    (
        SELECT (mx(from_lon) - x0) * side / extent AS ax, (my(from_lat) - y0) * side / extent AS ay,
               (mx(to_lon) - x0) * side / extent AS bx, (my(to_lat) - y0) * side / extent AS by,
               toUInt32(ceil(greatest(abs(bx - ax), abs(by - ay), 1))) AS steps,
               multiIf(highway LIKE 'motorway%' OR highway LIKE 'trunk%', (5, 255, 80, 60),
                       highway LIKE 'primary%' OR highway LIKE 'secondary%', (4, 255, 170, 50),
                       highway LIKE 'tertiary%' OR highway IN ('residential', 'unclassified', 'living_street', 'pedestrian'), (3, 190, 190, 200),
                       highway = 'cycleway', (2, 60, 220, 90),
                       highway IN ('footway', 'path', 'steps', 'track'), (1, 30, 80, 150),
                       (0, 50, 50, 60)) AS colour
        FROM osm_road_edges
        WHERE mercator_x >= x0 AND mercator_x < x0 + extent AND mercator_y >= y0 AND mercator_y < y0 + extent
    )
    ARRAY JOIN range(steps) AS step
    WHERE ax + (bx - ax) * step / steps >= 0 AND ay + (by - ay) * step / steps >= 0
)
WHERE x < side AND y < side
GROUP BY x, y
SETTINGS output_format_image_width = 1536, output_format_image_height = 1536
FORMAT PNG;
