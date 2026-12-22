-- Who talks to whom in the mouse visual cortex: synapses between cells of the V1 column by type.
SELECT pre.column_type AS from_type, post.column_type AS to_type, sum(c.synapses) AS synapses, count() AS connections, round(avg(c.size / c.synapses)) AS mean_cleft_size
FROM microns_connections AS c
INNER JOIN microns_nuclei AS pre ON pre.nucleus_id = c.pre_nucleus_id
INNER JOIN microns_nuclei AS post ON post.nucleus_id = c.post_nucleus_id
WHERE c.pre_nucleus_id > 0 AND c.post_nucleus_id > 0 AND pre.column_type != '' AND post.column_type != ''
GROUP BY from_type, to_type
ORDER BY synapses DESC;
