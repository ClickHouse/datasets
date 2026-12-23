-- The layers of the human cortex, drawn from its 49,379 cell bodies.
--
--     clickhouse client --database datasets --queries-file 03_the_layers_of_the_cortex.sql > layers.png
--
-- The slice is 3.4 mm across. The surface of the brain is at the upper right, the white matter at the lower left.
-- Neurons are large dots: pyramidal cells orange, spiny cells of other shapes yellow, interneurons blue. Glia are small:
-- oligodendrocytes violet, astrocytes green, microglia and precursors pink. The gray behind them is the density of synapses.
--
-- Nothing here draws a layer, they appear by themselves: layer 1 has almost no pyramidal cells, layer 2 begins with a
-- sharp edge of them, and the white matter is oligodendrocytes, some in rows.
WITH 1310 AS width, 820 AS height, 320 AS voxels_per_pixel, 200 AS left, 120 AS top
SELECT x, y, argMax(red, layer) AS r, argMax(green, layer) AS g, argMax(blue, layer) AS b
FROM
(
    SELECT toUInt16(intDiv(s.x, voxels_per_pixel) - left + dx) AS x, toUInt16(intDiv(s.y, voxels_per_pixel) - top + dy) AS y, 1 AS layer,
        cell_type IN ('PYRAMIDAL', 'SPINY_ATYPICAL', 'SPINY_STELLATE', 'INTERNEURON') AS is_neuron,
        multiIf(cell_type = 'PYRAMIDAL', (255, 120, 60), cell_type LIKE 'SPINY%', (255, 200, 80), cell_type = 'INTERNEURON', (70, 190, 255),
            cell_type = 'OLIGO', (150, 110, 230), cell_type = 'ASTROCYTE', (90, 220, 130), cell_type = 'MG_OPC', (230, 90, 170), (255, 60, 60)) AS color,
        toUInt8(color.1) AS red, toUInt8(color.2) AS green, toUInt8(color.3) AS blue
    FROM (SELECT * FROM h01_somas WHERE cell_type NOT IN ('UNKNOWN', 'UNCLASSIFIED_NEURON', 'C_SHAPED')) AS s
    ARRAY JOIN arrayMap(i -> i % 5 - 2, range(25)) AS dx, arrayMap(i -> intDiv(i, 5) - 2, range(25)) AS dy
    WHERE dx * dx + dy * dy <= if(is_neuron, 5, 1)
    UNION ALL
    SELECT toUInt16(intDiv(p.x, voxels_per_pixel) - left) AS x, toUInt16(intDiv(p.y, voxels_per_pixel) - top) AS y, 0, false, (0, 0, 0),
        toUInt8(least(60, count() / 8)) AS gray, gray, gray
    FROM h01_synapses AS p
    GROUP BY x, y
)
WHERE x < width AND y < height
GROUP BY x, y
SETTINGS output_format_image_width = 1310, output_format_image_height = 820
FORMAT PNG;
