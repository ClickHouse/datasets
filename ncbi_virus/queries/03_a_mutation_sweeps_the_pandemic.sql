-- Watching a mutation sweep the pandemic by searching the bases directly. SARS-CoV-2's spike
-- carries a furin cleavage site, PRRAR, that its closest known relatives lack; in the Wuhan-Hu-1
-- reference it is encoded CCTCGGCGGGCACGT. The P of PRRAR is codon 681, and the variants that
-- took over mutated exactly that codon - Alpha to histidine (P681H), Delta to arginine (P681R),
-- Omicron to histidine again (CCT to CAT and CGT). So the share of genomes still carrying the original nucleotides,
-- by year of collection, collapses.
--
-- position() over the sequence column is a brute-force scan of the bases, but only the rows of
-- one species and only the columns named are read.
SELECT
    collection_year AS year,
    count() AS genomes,
    countIf(position(sequence, 'CCTCGGCGGGCACGT') > 0) AS original_site,
    countIf(position(sequence, 'CATCGGCGGGCACGT') > 0) AS p681h,
    countIf(position(sequence, 'CGTCGGCGGGCACGT') > 0) AS p681r,
    round(original_site / genomes * 100, 1) AS pct_original
FROM datasets.ncbi_virus
WHERE family = 'Coronaviridae' AND species = 'Betacoronavirus pandemicum' AND completeness = 'complete'
  AND collection_year BETWEEN 2019 AND 2026
GROUP BY year
ORDER BY year;
