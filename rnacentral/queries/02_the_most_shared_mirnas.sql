-- MicroRNAs conserved across the most species: mature miRNA sequences shared verbatim by the
-- largest number of organisms - let-7 and miR-1 are among the most ancient.
SELECT
    s.urs,
    s.sequence,
    s.length,
    uniqExact(x.tax_id) AS species,
    any(x.gene) AS a_gene_name
FROM datasets.rnacentral_xrefs AS x
INNER JOIN datasets.rnacentral_sequences AS s ON s.urs = x.urs
WHERE x.rna_type = 'miRNA' AND s.length BETWEEN 18 AND 25
GROUP BY s.urs, s.sequence, s.length
ORDER BY species DESC
LIMIT 1000;
