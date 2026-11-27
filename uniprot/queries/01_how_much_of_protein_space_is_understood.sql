-- How much of known protein space is understood? UniProt grades each entry's evidence for
-- existence: 1 = seen as a protein, 2 = transcript, 3 = inferred from homology, 4 = predicted,
-- 5 = uncertain. Reviewed (Swiss-Prot) against unreviewed (TrEMBL), and how many entries carry a
-- described function at all.
SELECT
    reviewed,
    protein_existence,
    count() AS entries,
    round(countIf(has(arrayMap(c -> c.topic, comment_topics), 'FUNCTION')) / entries * 100, 1) AS pct_with_function,
    round(countIf(protein_name LIKE 'Uncharacterized%') / entries * 100, 1) AS pct_uncharacterized,
    round(avg(length)) AS avg_length
FROM datasets.uniprot_proteins
GROUP BY reviewed, protein_existence
ORDER BY reviewed DESC, protein_existence;
