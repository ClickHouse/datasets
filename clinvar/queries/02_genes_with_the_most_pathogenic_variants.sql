-- The genes with the most pathogenic and likely pathogenic variants, and how many of them each
-- variant type contributes. BRCA1 and BRCA2 lead because they are the most tested genes in the
-- world, not only because they are the most fragile.
SELECT
    gene_symbol,
    count() AS pathogenic_variants,
    countIf(type = 'single nucleotide variant') AS snvs,
    countIf(type = 'Deletion') AS deletions,
    countIf(type = 'Duplication') AS duplications,
    countIf(name LIKE '%p.%Ter)%') AS nonsense,
    max(number_submitters) AS max_submitters
FROM datasets.clinvar_variants
WHERE assembly = 'GRCh38'
  AND clinical_significance IN ('Pathogenic', 'Likely pathogenic', 'Pathogenic/Likely pathogenic')
  AND gene_symbol != '' AND position(gene_symbol, ';') = 0
GROUP BY gene_symbol
ORDER BY pathogenic_variants DESC
LIMIT 1000;
