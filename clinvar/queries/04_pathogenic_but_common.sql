-- "Pathogenic" variants that are common in the population. A variant causing a rare severe
-- disease cannot be carried by one person in fifty; when ClinVar says pathogenic and gnomAD says
-- the allele frequency is above 1%, either the disease is mild, recessive and common, or the
-- classification is wrong. Joins ClinVar to gnomAD's exomes on the VCF-style allele.
SELECT
    c.gene_symbol,
    c.name,
    c.clinical_significance,
    c.review_status,
    round(g.AF * 100, 2) AS gnomad_af_pct,
    g.grpmax AS most_frequent_in,
    round(g.AF_grpmax * 100, 2) AS af_there_pct,
    arrayStringConcat(arraySlice(c.phenotypes, 1, 2), '; ') AS conditions
FROM datasets.clinvar_variants AS c
INNER JOIN datasets.gnomad_exomes AS g
    ON g.chrom = concat('chr', c.chromosome) AND g.pos = c.position_vcf AND g.ref = c.ref_vcf AND g.alt = c.alt_vcf
WHERE c.assembly = 'GRCh38'
  AND c.clinical_significance IN ('Pathogenic', 'Likely pathogenic', 'Pathogenic/Likely pathogenic')
  AND empty(g.filters) AND g.AF > 0.01
ORDER BY g.AF DESC
LIMIT 1000;
