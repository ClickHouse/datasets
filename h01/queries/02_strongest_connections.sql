-- The strongest connections in the volume: pairs of cells joined by the most synapses. Most pairs share one; a few share dozens.
SELECT pre_segment_id, post_segment_id, count() AS synapses, countIf(type = 2) AS excitatory, any(pre_class) AS from_part, any(post_class) AS onto_part
FROM h01_synapses
WHERE pre_segment_id != 0 AND post_segment_id != 0 AND pre_segment_id != post_segment_id AND pre_class = 'AXON'
GROUP BY pre_segment_id, post_segment_id
HAVING synapses >= 10
ORDER BY synapses DESC
LIMIT 1000;
