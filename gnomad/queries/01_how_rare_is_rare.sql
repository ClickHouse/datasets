-- How rare is rare? The allele frequency spectrum of passing variants in 76,215 genomes: most
-- variants ever seen are carried by one person (singletons), and only a small fraction is common.
SELECT
    multiIf(AC = 1, '1. singleton', AC = 2, '2. doubleton', AF < 0.001, '3. < 0.1%',
            AF < 0.01, '4. 0.1-1%', AF < 0.05, '5. 1-5%', '6. common (5%+)') AS frequency,
    count() AS variants,
    round(variants / sum(variants) OVER () * 100, 1) AS pct,
    countIf(allele_type = 'snv') AS snvs,
    countIf(allele_type IN ('ins', 'del')) AS indels
FROM datasets.gnomad_genomes
WHERE empty(filters) AND AC > 0
GROUP BY frequency
ORDER BY frequency;
