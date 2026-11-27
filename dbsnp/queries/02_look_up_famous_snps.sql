-- Looking up famous SNPs by rs number: the APOE e2/e4 alleles (Alzheimer's risk), the lactase
-- persistence variant, the eye-colour variant in HERC2, and the CCR5 delta-32 deletion (HIV
-- resistance), with their frequency in gnomAD and the 1000 Genomes Project.
SELECT
    rs,
    concat(chrom, ':', toString(pos)) AS position,
    ref,
    alts,
    arrayStringConcat(arrayMap(g -> g.symbol, genes), ',') AS genes,
    freq['GnomAD'] AS gnomad_freq,
    freq['1000Genomes'] AS kg_freq
FROM datasets.dbsnp_variants
WHERE assembly = 'GRCh38' AND rs IN (7412, 429358, 4988235, 12913832, 333)
ORDER BY rs;
