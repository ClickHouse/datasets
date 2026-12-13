-- A Manhattan plot in a GROUP BY: the strongest association per megabase for LDL cholesterol
-- (biomarkers-30780), keeping only genome-wide significant windows - the loci of the trait.
SELECT
    chrom,
    intDiv(pos, 1000000) AS mb,
    max(neglog10_pval_meta_hq) AS peak,
    argMax(concat(ref, '>', alt, ' at ', toString(pos)), neglog10_pval_meta_hq) AS top_variant
FROM datasets.pan_ukb_sumstats
WHERE phenotype = 'biomarkers-30780-both_sexes-irnt'
GROUP BY chrom, mb
HAVING peak > 7.3
ORDER BY peak DESC
LIMIT 1000;
