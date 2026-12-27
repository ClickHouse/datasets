-- The direction of the streets in six cities: Chicago, New York and Barcelona above, Paris, Tokyo and London below. The
-- streets of one grid have one colour, whichever of its two directions they follow.
--
--     clickhouse client --database datasets --queries-file 20_street_directions.sql > streets.png
--
-- Chicago is one grid along the compass, New York is a patchwork of grids, and London has none. The hue is the angle
-- of the segment, taken modulo 90 degrees. A row of `osm_road_edges` is a segment between two nodes, and it is drawn as a
-- line: `range(steps)` has a point for every pixel along its longer side. The table is ordered by the Morton curve of the
-- Mercator coordinates, so only the squares of the six cities are read.
WITH 680 AS side, 0.2 AS degrees,
     [(-87.73, 41.95), (-74.06, 40.80), (2.07, 41.47), (2.25, 48.92), (139.65, 35.76), (-0.23, 51.57)] AS corners,
     toUInt32(0xFFFFFFFF * degrees / 360) AS extent,
     (lon) -> 0xFFFFFFFF * (lon + 180) / 360 AS mx,
     (lat) -> 0xFFFFFFFF * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi()) AS my,
     arrayMap(c -> toUInt32(mx(c.1)), corners) AS xs,
     arrayMap(c -> toUInt32(my(c.2)), corners) AS ys
SELECT toUInt16(px + (city - 1) % 3 * (side + 4)) AS x, toUInt16(py + intDiv(city - 1, 3) * (side + 4)) AS y,
       toUInt8(127.5 + 127.5 * cos(any(hue))) AS r,
       toUInt8(127.5 + 127.5 * cos(any(hue) - 2 * pi() / 3)) AS g,
       toUInt8(127.5 + 127.5 * cos(any(hue) + 2 * pi() / 3)) AS b
FROM
(
    SELECT city, hue, floor(ax + (bx - ax) * step / steps) AS px, floor(ay + (by - ay) * step / steps) AS py
    FROM
    (
        SELECT arrayFirstIndex((l, t) -> mercator_x >= l AND mercator_x < l + extent AND mercator_y >= t AND mercator_y < t + extent, xs, ys) AS city,
               (mx(from_lon) - xs[city]) * side / extent AS ax, (my(from_lat) - ys[city]) * side / extent AS ay,
               (mx(to_lon) - xs[city]) * side / extent AS bx, (my(to_lat) - ys[city]) * side / extent AS by,
               4 * atan2(by - ay, bx - ax) AS hue,
               toUInt32(ceil(greatest(abs(bx - ax), abs(by - ay), 1))) AS steps
        FROM osm_road_edges
        WHERE (   (mercator_x BETWEEN xs[1] AND xs[1] + extent - 1 AND mercator_y BETWEEN ys[1] AND ys[1] + extent - 1)
               OR (mercator_x BETWEEN xs[2] AND xs[2] + extent - 1 AND mercator_y BETWEEN ys[2] AND ys[2] + extent - 1)
               OR (mercator_x BETWEEN xs[3] AND xs[3] + extent - 1 AND mercator_y BETWEEN ys[3] AND ys[3] + extent - 1)
               OR (mercator_x BETWEEN xs[4] AND xs[4] + extent - 1 AND mercator_y BETWEEN ys[4] AND ys[4] + extent - 1)
               OR (mercator_x BETWEEN xs[5] AND xs[5] + extent - 1 AND mercator_y BETWEEN ys[5] AND ys[5] + extent - 1)
               OR (mercator_x BETWEEN xs[6] AND xs[6] + extent - 1 AND mercator_y BETWEEN ys[6] AND ys[6] + extent - 1))
          AND highway IN ('motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'pedestrian')
    )
    ARRAY JOIN range(steps) AS step
)
WHERE px >= 0 AND py >= 0 AND px < side AND py < side
GROUP BY x, y
SETTINGS output_format_image_width = 2048, output_format_image_height = 1364
FORMAT PNG;
