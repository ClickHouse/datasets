-- Every synapse onto the cell with the most inputs, in micrometers: a neuron drawn by what touches it.
WITH (SELECT post_root_id FROM microns_connections WHERE post_nucleus_id > 0 GROUP BY post_root_id ORDER BY sum(synapses) DESC LIMIT 1) AS cell
SELECT x * 4 / 1000 AS x_um, y * 4 / 1000 AS y_um, z * 40 / 1000 AS z_um, size
FROM microns_synapses
WHERE post_root_id = cell
ORDER BY y_um;
