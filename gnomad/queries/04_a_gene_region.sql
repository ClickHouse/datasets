-- Every passing variant in a gene region, the way a genome browser shows it: BRCA1 on chromosome
-- 17 (GRCh38 43,044,295-43,125,483). The sort key is the position, so this reads a few granules
-- of a 760-million-row table.
SELECT
    pos,
    ref,
    alt,
    AC,
    round(AF * 100, 4) AS af_pct,
    arrayFirst(t -> t.mane_select != '', vep).consequence AS consequence,
    arrayFirst(t -> t.mane_select != '', vep).hgvsp AS protein_change,
    cadd_phred
FROM datasets.gnomad_genomes
WHERE chrom = 'chr17' AND pos BETWEEN 43044295 AND 43125483 AND empty(filters) AND AC > 0
ORDER BY AF DESC
LIMIT 1000;
