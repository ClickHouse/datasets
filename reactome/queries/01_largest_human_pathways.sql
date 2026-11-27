-- The top-level human pathways and how many proteins take part in each, counting every protein of
-- every sub-pathway (the all_levels mappings).
SELECT
    p.name AS pathway,
    uniqExact(m.identifier) AS proteins
FROM datasets.reactome_mappings AS m
INNER JOIN datasets.reactome_pathways AS p ON p.pathway_id = m.target_id
WHERE m.source = 'UniProt' AND m.level = 'all_levels' AND p.species = 'Homo sapiens'
  AND m.target_id NOT IN (SELECT child FROM datasets.reactome_hierarchy)
GROUP BY pathway
ORDER BY proteins DESC;
