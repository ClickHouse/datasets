-- How dbSNP grew: RS records by the build that created them. A few million in the early 2000s,
-- then the sequencing-era floods - 1000 Genomes, then the population projects and gnomAD that
-- added hundreds of millions of rare variants at a time.
SELECT
    build_id,
    count() AS created,
    countIf(common) AS common_now,
    round(countIf(variant_class = 'SNV') / created * 100, 1) AS pct_snv
FROM datasets.dbsnp_variants
WHERE assembly = 'GRCh38' AND build_id IS NOT NULL
GROUP BY build_id
ORDER BY build_id;
