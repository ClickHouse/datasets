-- The high-confidence network around human TP53: its partners with a combined score of 900 or more,
-- the evidence behind each, and the partner's name - one organism's slice of twenty billion rows.
SELECT
    p.preferred_name AS partner,
    l.combined_score,
    l.experiments,
    l.database,
    l.textmining,
    l.coexpression
FROM datasets.string_links AS l
INNER JOIN datasets.string_proteins AS p ON p.tax_id = 9606 AND p.protein_id = l.protein2
WHERE l.tax_id = 9606 AND l.protein1 = '9606.ENSP00000269305' AND l.combined_score >= 900
ORDER BY l.combined_score DESC
LIMIT 1000;
