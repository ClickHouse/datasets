-- The hubs of the brain: neurons by the number of synapses they receive, with their type.
SELECT c.post_root_id AS neuron, any(n.cell_type) AS cell_type, any(n.super_class) AS super_class, sum(c.synapses) AS inputs, uniqExact(c.pre_root_id) AS partners
FROM flywire_connections AS c
INNER JOIN flywire_neurons AS n ON n.root_id = c.post_root_id
GROUP BY neuron
ORDER BY inputs DESC
LIMIT 1000;
