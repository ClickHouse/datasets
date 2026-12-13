-- Which genes cannot tolerate being broken? Count high-confidence loss-of-function variants (LOFTEE
-- HC, on the MANE Select transcript) per gene in 731 k exomes, against the gene's synonymous
-- variants as a yardstick. Genes essential to life have far fewer LoF variants than their size
-- predicts - the idea behind gnomAD's constraint scores, in one GROUP BY.
SELECT
    t.symbol AS gene,
    countIf(t.lof = 'HC') AS lof_variants,
    countIf(t.consequence = 'synonymous_variant') AS synonymous_variants,
    round(lof_variants / greatest(synonymous_variants, 1), 3) AS lof_per_synonymous,
    sumIf(AC, t.lof = 'HC') AS lof_allele_count
FROM datasets.gnomad_exomes
ARRAY JOIN vep AS t
WHERE empty(filters) AND AC > 0 AND t.mane_select != ''
GROUP BY gene
HAVING synonymous_variants >= 200
ORDER BY lof_per_synonymous ASC
LIMIT 1000;
