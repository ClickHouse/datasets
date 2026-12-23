-- All 166 million synapses of the human sample: excitatory ones orange, inhibitory ones blue.
--
--     clickhouse client --database datasets --queries-file 04_every_synapse.sql > synapses.png
--
-- The same view as the layers. A cell body has no synapses inside, so the cells are the dark specks, and the
-- blood vessels are the dark holes and tubes. Layer 1, at the upper right, is rich in inhibitory synapses.
--
-- The straight vertical edges on the right are not anatomy. The number of synapses found drops there by
-- 15 to 25% from one column of pixels to the next, a seam of the processing: do not compare densities across it.
WITH 1310 AS width, 820 AS height, 320 AS voxels_per_pixel, 200 AS left, 120 AS top,
    pixels AS
    (
        SELECT toInt32(intDiv(x, voxels_per_pixel)) - left AS px, toInt32(intDiv(y, voxels_per_pixel)) - top AS py,
            countIf(type = 2) AS excitatory, countIf(type = 1) AS inhibitory
        FROM h01_synapses
        GROUP BY px, py
    ),
    (SELECT quantile(0.995)(excitatory + inhibitory) FROM pixels) AS bright
SELECT toUInt16(px) AS x, toUInt16(py) AS y,
    toUInt8(255 * least(1, pow(1.6 * excitatory / bright, 0.8))) AS r,
    toUInt8(255 * least(1, pow((0.7 * excitatory + 1.2 * inhibitory) / bright, 0.8))) AS g,
    toUInt8(255 * least(1, pow(2.6 * inhibitory / bright, 0.8))) AS b
FROM pixels
WHERE px BETWEEN 0 AND width - 1 AND py BETWEEN 0 AND height - 1
SETTINGS output_format_image_width = 1310, output_format_image_height = 820
FORMAT PNG;
