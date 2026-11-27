-- Genetic diversity by population, from the genotypes themselves: how many alternate alleles each
-- person carries on chromosome 22, averaged per population. African populations carry the most
-- variation - the out-of-Africa bottleneck, in one aggregation over the genotype arrays.
SELECT
    s.superpopulation,
    s.population,
    count() AS people,
    round(avg(c.alt_alleles)) AS alt_alleles_per_person_chr22
FROM
(
    SELECT sample_index, count() AS alt_alleles
    FROM datasets.thousand_genomes_variants
    ARRAY JOIN arrayConcat(hap1_alt, hap2_alt) AS sample_index
    WHERE chrom = 'chr22'
    GROUP BY sample_index
) AS c
INNER JOIN datasets.thousand_genomes_samples AS s USING (sample_index)
WHERE s.father = '' AND s.mother = ''
GROUP BY s.superpopulation, s.population
ORDER BY alt_alleles_per_person_chr22 DESC;
