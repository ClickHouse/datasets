-- The largest neuron of the fly brain, drawn from its skeleton: the paired giant interneuron CT1, seen from the front.
WITH (SELECT root_id FROM flywire_neurons WHERE cell_type = 'CT1' ORDER BY root_id LIMIT 1) AS neuron
SELECT intDiv(x, 4000) AS px, intDiv(y, 4000) AS py, count() AS nodes
FROM flywire_skeleton_nodes
WHERE root_id = neuron
GROUP BY px, py
ORDER BY py, px;
