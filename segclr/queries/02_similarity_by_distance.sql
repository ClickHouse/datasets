-- Along one mouse neuron: how the look of two points drifts apart with the distance between them, in micrometers.
WITH points AS
(
    SELECT node_id, [x / 1000, y / 1000, z / 1000] AS position, embedding
    FROM segclr_minnie65_v943
    WHERE segment_id = 864691136225238462
    ORDER BY cityHash64(node_id)
    LIMIT 2000
)
SELECT exp2(floor(log2(L2Distance(a.position, b.position)))) AS from_um, count() AS pairs, round(avg(cosineDistance(a.embedding, b.embedding)), 3) AS mean_cosine_distance
FROM points AS a
CROSS JOIN points AS b
WHERE a.node_id < b.node_id AND L2Distance(a.position, b.position) >= 1
GROUP BY from_um
ORDER BY from_um;
