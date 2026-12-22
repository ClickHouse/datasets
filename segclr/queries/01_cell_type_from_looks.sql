-- Does a cell's look give away its type? Every sampled human cell gets the type of the most similar other cell.
WITH cells AS
(
    SELECT e.segment_id AS id, any(s.cell_type) AS type, avgForEach(e.embedding) AS v
    FROM segclr_h01 AS e
    INNER JOIN h01_somas AS s ON s.c3_segment_id = e.segment_id
    WHERE e.segment_id IN (SELECT c3_segment_id FROM h01_somas WHERE c3_segment_id != 0 AND cell_type != '' AND cityHash64(c3_segment_id) % 20 = 0)
    GROUP BY id
    HAVING count() >= 100
)
SELECT type, count() AS cells, countIf(type = nearest) AS same_type, round(100 * same_type / cells, 1) AS percent, topK(3)(nearest) AS most_similar_types
FROM
(
    SELECT a.id, any(a.type) AS type, argMin(b.type, cosineDistance(a.v, b.v)) AS nearest
    FROM cells AS a
    CROSS JOIN cells AS b
    WHERE a.id != b.id
    GROUP BY a.id
)
GROUP BY type
ORDER BY cells DESC;
