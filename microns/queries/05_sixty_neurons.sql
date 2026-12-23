-- Sixty neurons of the mouse visual cortex, out of the 76,980 with a skeleton, each in its own color.
--
--     clickhouse client --database datasets --queries-file 05_sixty_neurons.sql > neurons.png
--
-- The picture is 1.3 mm across and the surface of the brain is at the top. They are picked at random among the neurons
-- with over 5 mm of branches. Axons are drawn darker than dendrites. Pyramidal cells of the deep layers send one trunk
-- all the way up, where it opens into a tuft; the axons of the others make the dense clouds. Many axons
-- end early: those were not proofread.
WITH 1290 AS width, 820 AS height, 310 AS left, 295 AS top,          -- one pixel is one micrometer
    picked AS (SELECT nucleus_id FROM microns_skeletons WHERE path_length > 5e6 ORDER BY cityHash64(nucleus_id) LIMIT 60),
    nodes AS (SELECT nucleus_id, node, parent, type, x - left AS px, y - top AS py FROM microns_skeleton_nodes WHERE nucleus_id IN (picked))
SELECT x, y, any(red) AS r, any(green) AS g, any(blue) AS b
FROM
(
    -- A node is joined to its parent by a line of eight dots.
    SELECT toUInt16(n.px + (p.px - n.px) * step / 8) AS x, toUInt16(n.py + (p.py - n.py) * step / 8) AS y,
        cityHash64(n.nucleus_id) % 1000 / 1000 * 2 * pi() AS hue, if(n.type = 2, 0.6, 1) AS light,
        toUInt8(light * (140 + 115 * sin(hue))) AS red, toUInt8(light * (140 + 115 * sin(hue + 2.094))) AS green, toUInt8(light * (140 + 115 * sin(hue + 4.189))) AS blue
    FROM nodes AS n
    INNER JOIN nodes AS p ON p.nucleus_id = n.nucleus_id AND p.node = n.parent
    ARRAY JOIN range(8) AS step
    WHERE least(n.px, n.py, p.px, p.py) >= 0
)
WHERE x < width AND y < height
GROUP BY x, y
SETTINGS output_format_image_width = 1290, output_format_image_height = 820
FORMAT PNG;
