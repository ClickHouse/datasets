-- The entire nervous system of a male fly, colored by what its 45.7 million synapses release.
--
--     clickhouse client --database datasets --queries-file 04_transmitters_of_the_nervous_system.sql > transmitters.png
--
-- The brain is on the left with an optic lobe above and below it, and the nerve cord, which runs the legs and wings, is
-- on the right; the thin thread between them is the neck. Acetylcholine is red, glutamate green, GABA blue, dopamine, serotonin
-- and octopamine magenta, histamine cyan. The cyan corners are where the photoreceptors end, and histamine is what they
-- release. The stripes of the optic lobes are the layers of the medulla.
--
-- The transmitters are predicted from the images, and one prediction is wrong on a large scale: the magenta lobes on the
-- left are the mushroom bodies, whose Kenyon cells are predicted as dopamine but use acetylcholine, as consensus_nt in
-- flyem_malecns_neurons says. The thin straight lines are where the sample was cut into slabs.
WITH 1260 AS width, 890 AS height, 100 AS voxels_per_pixel, 90 AS left, 40 AS top,
    pixels AS
    (
        SELECT toInt32(intDiv(z, voxels_per_pixel)) - left AS px, toInt32(intDiv(x, voxels_per_pixel)) - top AS py, count() AS synapses,
            avg(acetylcholine) AS ach, avg(glutamate) AS glu, avg(gaba) AS gab, avg(dopamine + serotonin + octopamine) AS amines, avg(histamine) AS his,
            0.02 + pow(ach + 2.5 * amines, 1.7) AS red, 0.02 + pow(1.6 * glu + 0.3 * ach + 2 * his, 1.7) AS green, 0.02 + pow(1.5 * gab + 2.5 * amines + 2 * his, 1.7) AS blue,
            greatest(red, green, blue) AS most
        FROM flyem_malecns_tbars
        GROUP BY px, py
    ),
    (SELECT quantile(0.995)(synapses) FROM pixels) AS bright
SELECT toUInt16(px) AS x, toUInt16(py) AS y, toUInt8(light * red / most) AS r, toUInt8(light * green / most) AS g, toUInt8(light * blue / most) AS b
FROM (SELECT *, 255 * least(1, pow(synapses / bright, 0.55)) AS light FROM pixels)
WHERE px BETWEEN 0 AND width - 1 AND py BETWEEN 0 AND height - 1
SETTINGS output_format_image_width = 1260, output_format_image_height = 890
FORMAT PNG;
