-- Where in genes the catalogued variants fall: dbSNP's functional flags across the GRCh38
-- records, and how many of each are common and how many have a clinical classification.
SELECT
    multiIf(nonsense, 'nonsense', nonsynonymous_frameshift, 'frameshift', missense, 'missense',
            splice_donor OR splice_acceptor, 'splice site', synonymous, 'synonymous',
            utr5 OR utr3, 'UTR', intron, 'intron', gene_region5 OR gene_region3, 'near gene', 'intergenic') AS location,
    count() AS variants,
    countIf(common) AS common,
    countIf(notEmpty(clinical_significance)) AS clinically_annotated
FROM datasets.dbsnp_variants
WHERE assembly = 'GRCh38'
GROUP BY location
ORDER BY variants DESC;
