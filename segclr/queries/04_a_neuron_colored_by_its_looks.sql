-- One human neuron, colored by nothing but its embeddings.
--
--     clickhouse client --database datasets --queries-file 04_a_neuron_colored_by_its_looks.sql > neuron.png
--
-- A pyramidal cell of layer 3, 0.9 mm across. Red, green and blue are the three of the 64 values that vary most within it. The network
-- was never told what an axon is, yet the axon and its branches come out cyan, the dendrites red and the cell body blue.
-- The synapses in h01_synapses agree: the cell is cyan at 99% of those its axon makes, and at 7% of those its dendrites receive.
-- For other cells take c3_segment_id from h01_somas.
WITH 2194765633 AS cell, 1024 AS side,
    (SELECT arraySlice(arrayReverseSort(i -> variance[i], range(1, 65)), 1, 3) FROM (SELECT varPopForEach(embedding) AS variance FROM segclr_h01 WHERE segment_id = cell)) AS dims,
    (SELECT (min(x), min(y), greatest(max(x) - min(x), max(y) - min(y)) / (side - 20)) FROM segclr_h01 WHERE segment_id = cell) AS box,
    (SELECT (quantiles(0.05, 0.95)(embedding[dims[1]]), quantiles(0.05, 0.95)(embedding[dims[2]]), quantiles(0.05, 0.95)(embedding[dims[3]]))
     FROM segclr_h01 WHERE segment_id = cell) AS ranges
SELECT toUInt16((e.x - box.1) / box.3 + 10 + dx) AS x, toUInt16((e.y - box.2) / box.3 + 10 + dy) AS y,
    toUInt8(avg(40 + 215 * least(1, greatest(0, (embedding[dims[1]] - ranges.1[1]) / (ranges.1[2] - ranges.1[1]))))) AS r,
    toUInt8(avg(40 + 215 * least(1, greatest(0, (embedding[dims[2]] - ranges.2[1]) / (ranges.2[2] - ranges.2[1]))))) AS g,
    toUInt8(avg(40 + 215 * least(1, greatest(0, (embedding[dims[3]] - ranges.3[1]) / (ranges.3[2] - ranges.3[1]))))) AS b
FROM segclr_h01 AS e
ARRAY JOIN [0, 1, 0, 1] AS dx, [0, 0, 1, 1] AS dy
WHERE segment_id = cell
GROUP BY x, y
SETTINGS output_format_image_width = 1024, output_format_image_height = 1024
FORMAT PNG;
