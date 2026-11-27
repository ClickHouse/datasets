-- How much of each organism's proteome AlphaFold can fold confidently. The share of Google
-- DeepMind models per organism with mean pLDDT above 90 (very high) and below 50 (mostly
-- disordered), for well-studied organisms. Bacterial proteomes fold best; animals carry far more
-- intrinsically disordered protein.
SELECT
    organism,
    count() AS models,
    round(countIf(mean_plddt >= 90) / models * 100, 1) AS pct_very_high,
    round(countIf(mean_plddt < 50) / models * 100, 1) AS pct_very_low,
    round(avg(fraction_plddt_very_high) * 100, 1) AS pct_residues_very_high
FROM datasets.alphafold_models
WHERE provider = 'GDM' AND organism IN ('Homo sapiens', 'Mus musculus', 'Drosophila melanogaster',
    'Caenorhabditis elegans', 'Saccharomyces cerevisiae (strain ATCC 204508 / S288c)',
    'Arabidopsis thaliana', 'Escherichia coli (strain K12)', 'Mycobacterium tuberculosis (strain ATCC 25618 / H37Rv)',
    'Plasmodium falciparum (isolate 3D7)', 'Danio rerio')
GROUP BY organism
ORDER BY pct_very_high DESC;
