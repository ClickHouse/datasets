-- In nr, one entry stands for every record with an identical sequence. The entries that stand for
-- the most records and the most organisms: proteins conserved letter-for-letter across thousands of
-- bacterial genomes.
SELECT
    length(accessions) AS records,
    length(arrayDistinct(tax_ids)) AS taxa,
    length,
    titles[1] AS example_title
FROM datasets.blast_sequences
WHERE db = 'nr'
ORDER BY records DESC
LIMIT 1000;
