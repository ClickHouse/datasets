-- Variants in genes whose frequency differs most between populations, from dbSNP's per-study
-- frequencies: two East Asian cohorts (Korean Reference Genome, KOREAN; Tohoku Medical Megabank,
-- TOMMO) against ALFA's frequency pooled over dbGaP studies, which are mostly of European
-- ancestry. Large, consistent gaps mark alleles shaped by local selection or drift.
SELECT
    rs,
    arrayStringConcat(arrayMap(g -> g.symbol, genes), ',') AS genes,
    round(freq['KOREAN'][2], 3) AS korean,
    round(freq['TOMMO'][2], 3) AS japanese,
    round(freq['dbGaP_PopFreq'][2], 3) AS alfa_pooled,
    round(abs(korean - alfa_pooled), 3) AS gap
FROM datasets.dbsnp_variants
WHERE assembly = 'GRCh38' AND length(alts) = 1
  AND mapContains(freq, 'KOREAN') AND mapContains(freq, 'TOMMO') AND mapContains(freq, 'dbGaP_PopFreq')
  AND freq['dbGaP_PopFreq'][2] IS NOT NULL AND freq['KOREAN'][2] IS NOT NULL
  AND notEmpty(genes)
ORDER BY gap DESC
LIMIT 1000;
