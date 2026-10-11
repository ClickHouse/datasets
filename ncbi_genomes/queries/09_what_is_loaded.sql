-- Row counts and freshness for every table in the dataset.
-- The ORDER BY has to sit outside the union: an alias from the first branch is not in scope after
-- UNION ALL, so `ORDER BY rows` against the union itself is an unknown identifier.
SELECT * FROM (
    SELECT 'ncbi_assemblies' AS table, count() AS rows, max(retrieved_at) AS retrieved FROM ncbi_assemblies
    UNION ALL SELECT 'ncbi_taxonomy', count(), max(retrieved_at) FROM ncbi_taxonomy
    UNION ALL SELECT 'ncbi_checkm', count(), max(retrieved_at) FROM ncbi_checkm
    UNION ALL SELECT 'ncbi_ani', count(), max(retrieved_at) FROM ncbi_ani
    UNION ALL SELECT 'ncbi_fcs', count(), max(retrieved_at) FROM ncbi_fcs
    UNION ALL SELECT 'ncbi_species_genome_size', count(), max(retrieved_at) FROM ncbi_species_genome_size
)
ORDER BY rows DESC;
