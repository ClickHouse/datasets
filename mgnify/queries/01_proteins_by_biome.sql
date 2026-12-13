-- Where metagenomic proteins come from: protein counts by top-level biome lineage.
SELECT
    lineage_prefix AS biome,
    mgyp_count AS proteins
FROM datasets.mgnify_biome_counts
ORDER BY proteins DESC
LIMIT 1000;
