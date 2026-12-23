-- The whole brain of a fly: all 268 million skeleton points of its 139 thousand neurons, seen from the front.
--
--     clickhouse client --database datasets --queries-file 04_the_whole_brain.sql > brain.png
--
-- Color is the kind of neuron: optic lobes blue, central brain orange, sensory neurons green, those that carry vision
-- into the brain and back magenta, and those that connect it to the body yellow. The green fringes on both sides are the
-- photoreceptors, the green tuft on top is the nerve of the three simple eyes, the two green stubs below come
-- from the antennae, and the hole in the middle is where the gullet passes through the brain.
WITH 1320 AS width, 640 AS height, 640 AS nm_per_pixel, 120 AS left, 60 AS top,
    pixels AS
    (
        SELECT toInt32(s.x / nm_per_pixel) - left AS px, toInt32(s.y / nm_per_pixel) - top AS py,
            sum(n.color.1) AS red, sum(n.color.2) AS green, sum(n.color.3) AS blue, greatest(red, green, blue) AS most
        FROM flywire_skeleton_nodes AS s
        INNER JOIN
        (
            SELECT root_id, multiIf(super_class = 'optic', (0.05, 0.25, 0.5), super_class = 'central', (1.0, 0.45, 0.1), super_class = 'sensory', (0.2, 0.8, 0.3),
                super_class IN ('visual_projection', 'visual_centrifugal'), (0.9, 0.2, 0.7),
                super_class IN ('ascending', 'descending', 'motor', 'sensory_ascending'), (1.0, 1.0, 0.2), (0.2, 0.2, 0.2)) AS color
            FROM flywire_neurons
        ) AS n USING (root_id)
        GROUP BY px, py
    )
-- The hue is the mixture and the brightness is the logarithm of how much there is, so a dense place does not turn white.
SELECT toUInt16(px) AS x, toUInt16(py) AS y, toUInt8(light * red / most) AS r, toUInt8(light * green / most) AS g, toUInt8(light * blue / most) AS b
FROM (SELECT *, 255 * least(1, pow(log1p(most) / log1p(900), 1.3)) AS light FROM pixels)
WHERE px BETWEEN 0 AND width - 1 AND py BETWEEN 0 AND height - 1
SETTINGS output_format_image_width = 1320, output_format_image_height = 640
FORMAT PNG;
