-- The largest neurons of the fly brain: the pair called CT1, one for each eye.
--
--     clickhouse client --database datasets --queries-file 03_draw_a_neuron.sql > ct1.png
--
-- Each cell fills an optic lobe and is tied to the middle of the brain by one thin fiber. Color is depth: yellow is
-- the front of the head, blue the back. Put another cell_type in the first line to draw that one instead.
WITH (SELECT groupArray(root_id) FROM flywire_neurons WHERE cell_type = 'CT1') AS neurons,
    1320 AS width, 640 AS height, 640 AS nm_per_pixel, 120 AS left, 60 AS top,
    nodes AS (SELECT root_id, node, parent, x / nm_per_pixel - left AS px, y / nm_per_pixel - top AS py, z FROM flywire_skeleton_nodes WHERE has(neurons, root_id))
SELECT x, y, argMin(red, z) AS r, argMin(green, z) AS g, argMin(blue, z) AS b     -- what is in front hides what is behind
FROM
(
    SELECT toUInt16(n.px + (p.px - n.px) * step / 6) AS x, toUInt16(n.py + (p.py - n.py) * step / 6) AS y, n.z AS z, least(1, n.z / 250000) AS depth,
        toUInt8(255 - 190 * depth) AS red, toUInt8(190 - 90 * depth) AS green, toUInt8(80 + 175 * depth) AS blue
    FROM nodes AS n
    INNER JOIN nodes AS p ON p.root_id = n.root_id AND p.node = n.parent
    ARRAY JOIN range(6) AS step
    WHERE least(n.px, n.py, p.px, p.py) >= 0
)
WHERE x < width AND y < height
GROUP BY x, y
SETTINGS output_format_image_width = 1320, output_format_image_height = 640
FORMAT PNG;
