-- Search by example: the points of other mouse cells that look most like one given point, in one range of segment ids.
WITH (SELECT embedding FROM segclr_minnie65_v343 WHERE segment_id = 864691135373652041 ORDER BY node_id LIMIT 1) AS example
SELECT segment_id, node_id, x, y, z, round(cosineDistance(embedding, example), 4) AS distance
FROM segclr_minnie65_v343
WHERE segment_id BETWEEN 864691135370000000 AND 864691135375000000 AND segment_id != 864691135373652041
ORDER BY distance
LIMIT 1000;
