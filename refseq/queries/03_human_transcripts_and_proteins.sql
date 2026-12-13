-- The human reference transcriptome: curated against predicted transcripts and proteins, and the
-- genes with the most curated transcript variants.
SELECT
    arrayFirst(q -> q.name = 'gene', arrayFirst(f -> f.key = 'gene', features).qualifiers).value AS gene,
    countIf(startsWith(accession, 'NM_')) AS curated_mrnas,
    countIf(startsWith(accession, 'XM_')) AS predicted_mrnas,
    max(length) AS longest_transcript
FROM datasets.refseq_rna
WHERE organism = 'Homo sapiens'
GROUP BY gene
ORDER BY curated_mrnas DESC
LIMIT 1000;
