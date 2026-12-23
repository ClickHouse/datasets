-- The 120 biggest neurons of the central fly brain, each in its own color, the nearest in front.
--
--     clickhouse client --database datasets --queries-file 05_the_biggest_neurons.sql > neurons.png
--
-- A few cells are enough to show the shape of the brain, because some fill a whole region: the solid patches are single neurons.
-- Those of the optic lobes alone are left out.
WITH 1320 AS width, 640 AS height, 640 AS nm_per_pixel, 120 AS left, 60 AS top,
    biggest AS
    (
        SELECT root_id FROM flywire_skeleton_nodes
        WHERE root_id IN (SELECT root_id FROM flywire_neurons WHERE super_class IN ('central', 'descending', 'ascending', 'motor', 'visual_projection', 'visual_centrifugal'))
        GROUP BY root_id
        ORDER BY count() DESC, root_id
        LIMIT 120
    ),
    nodes AS (SELECT root_id, node, parent, x / nm_per_pixel - left AS px, y / nm_per_pixel - top AS py, z FROM flywire_skeleton_nodes WHERE root_id IN (biggest))
SELECT x, y, argMin(red, z) AS r, argMin(green, z) AS g, argMin(blue, z) AS b
FROM
(
    SELECT toUInt16(n.px + (p.px - n.px) * step / 6) AS x, toUInt16(n.py + (p.py - n.py) * step / 6) AS y, n.z AS z,
        cityHash64(n.root_id) % 1000 / 1000 * 2 * pi() AS hue, 1 - 0.55 * least(1, n.z / 270000) AS light,
        toUInt8(light * (140 + 115 * sin(hue))) AS red, toUInt8(light * (140 + 115 * sin(hue + 2.094))) AS green, toUInt8(light * (140 + 115 * sin(hue + 4.189))) AS blue
    FROM nodes AS n
    INNER JOIN nodes AS p ON p.root_id = n.root_id AND p.node = n.parent
    ARRAY JOIN range(6) AS step
    WHERE least(n.px, n.py, p.px, p.py) >= 0
)
WHERE x < width AND y < height
GROUP BY x, y
SETTINGS output_format_image_width = 1320, output_format_image_height = 640
FORMAT PNG;
