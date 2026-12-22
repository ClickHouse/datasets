-- Search by example: the points of other mouse cells that look most like one given point, in a thousandth of the volume's segments.
WITH (SELECT embedding FROM segclr_minnie65_v343 WHERE segment_id = 864691135373652041 ORDER BY node_id LIMIT 1) AS example
SELECT segment_id, node_id, x, y, z, round(cosineDistance(embedding, example), 4) AS distance
FROM segclr_minnie65_v343
WHERE segment_id % 1000 = 7 AND segment_id != 864691135373652041
ORDER BY distance
LIMIT 1000;
