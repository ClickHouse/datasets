-- The tree of life as UniProt holds it: proteins per superkingdom and phylum, how many are
-- reviewed, and how many organisms. Bacteria dominate by sheer number of sequenced genomes.
SELECT
    lineage[1] AS superkingdom,
    lineage[2] AS phylum,
    count() AS proteins,
    countIf(reviewed) AS reviewed,
    uniqExact(tax_id) AS organisms
FROM datasets.uniprot_proteins
GROUP BY superkingdom, phylum
ORDER BY proteins DESC
LIMIT 1000;
