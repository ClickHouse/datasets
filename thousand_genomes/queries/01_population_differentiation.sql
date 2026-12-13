-- The variants most differentiated between continents: allele frequency in each superpopulation,
-- for common variants with the largest gap between the highest and lowest. Pigmentation, lactase
-- persistence and immune genes are classic examples of what turns up.
SELECT
    chrom, pos, ref, alt,
    round(AF_AFR, 3) AS afr, round(AF_AMR, 3) AS amr, round(AF_EAS, 3) AS eas,
    round(AF_EUR, 3) AS eur, round(AF_SAS, 3) AS sas,
    round(greatest(AF_AFR, AF_AMR, AF_EAS, AF_EUR, AF_SAS) - least(AF_AFR, AF_AMR, AF_EAS, AF_EUR, AF_SAS), 3) AS spread
FROM datasets.thousand_genomes_variants
WHERE AF > 0.05
ORDER BY spread DESC
LIMIT 1000;
