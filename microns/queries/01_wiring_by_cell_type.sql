-- Who talks to whom in the mouse visual cortex: synapses between cells of the V1 column, excitatory and inhibitory.
SELECT pre.column_class AS from_class, post.column_class AS to_class, sum(c.synapses) AS synapses, count() AS connections, round(avg(c.size / c.synapses)) AS mean_cleft_size
FROM microns_connections AS c
INNER JOIN microns_nuclei AS pre ON pre.nucleus_id = c.pre_nucleus_id
INNER JOIN microns_nuclei AS post ON post.nucleus_id = c.post_nucleus_id
WHERE c.pre_nucleus_id > 0 AND c.post_nucleus_id > 0 AND c.pre_root_id != c.post_root_id AND pre.column_class != '' AND post.column_class != ''
GROUP BY from_class, to_class
ORDER BY synapses DESC;
