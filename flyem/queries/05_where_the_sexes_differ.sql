-- Where the nervous system of a male fly differs from a female one.
--
--     clickhouse client --database datasets --queries-file 05_where_the_sexes_differ.sql > sexes.png
--
-- The same view as the transmitters. Gray are all the synapses, red those of the 1,420 neurons that only males have, and blue those
-- of the 948 that both sexes have in different shapes, the likely ones included. They gather in an arch on each side of the
-- central brain, and almost miss the mushroom bodies and the outer eye.
WITH 1260 AS width, 890 AS height, 100 AS voxels_per_pixel, 90 AS left, 40 AS top
SELECT toUInt16(px) AS x, toUInt16(py) AS y,
    toUInt8(least(255, 55 * gray + 255 * only_male)) AS r,
    toUInt8(least(255, 60 * gray + 60 * only_male + 170 * different)) AS g,
    toUInt8(least(255, 80 * gray + 75 * only_male + 255 * different)) AS b
FROM
(
    SELECT toInt32(intDiv(t.z, voxels_per_pixel)) - left AS px, toInt32(intDiv(t.x, voxels_per_pixel)) - top AS py,
        least(1, pow(count() / 60, 0.6)) AS gray,
        least(1, log1p(countIf(n.dimorphism LIKE '%male-specific')) / 3.2) AS only_male,
        least(1, log1p(countIf(n.dimorphism LIKE '%dimorphic')) / 3.6) AS different
    FROM flyem_malecns_tbars AS t
    LEFT JOIN flyem_malecns_neurons AS n USING (body)
    GROUP BY px, py
)
WHERE px BETWEEN 0 AND width - 1 AND py BETWEEN 0 AND height - 1
SETTINGS output_format_image_width = 1260, output_format_image_height = 890
FORMAT PNG;
