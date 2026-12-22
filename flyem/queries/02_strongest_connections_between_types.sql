-- The wiring diagram of the male fly by cell type: the pairs of types joined by the most synapses.
SELECT pre.type AS from_type, post.type AS to_type, any(pre.consensus_nt) AS transmitter, sum(c.weight) AS synapses, count() AS neuron_pairs
FROM flyem_malecns_connections AS c
INNER JOIN (SELECT body, type, consensus_nt FROM flyem_malecns_neurons WHERE type != '') AS pre ON pre.body = c.body_pre
INNER JOIN (SELECT body, type FROM flyem_malecns_neurons WHERE type != '') AS post ON post.body = c.body_post
WHERE c.weight >= 5
GROUP BY from_type, to_type
ORDER BY synapses DESC
LIMIT 1000;
