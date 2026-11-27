-- RNA expression of every human gene across tissues, brain regions, single cell types, immune cells
-- and cell lines, from the Human Protein Atlas - one row per (dataset, gene, sample). The datasets
-- are the Atlas's own downloadable tables, stacked:
--   tissue_consensus   consensus of HPA and GTEx, nTPM          rna_tissue_consensus.tsv
--   tissue_hpa         HPA's own tissue RNA-seq                  rna_tissue_hpa.tsv
--   tissue_gtex        GTEx tissue RNA-seq, normalised by HPA    rna_tissue_gtex.tsv
--   brain_region       HPA brain regions                         rna_brain_region_hpa.tsv
--   single_cell_type   single-cell RNA-seq, nCPM                 rna_single_cell_type.tsv
--   immune_cell        blood immune cell types                   rna_immune_cell.tsv
--   cell_line          1,000+ human cell lines                   rna_celline.tsv
ATTACH TABLE datasets.hpa_rna_expression UUID '9312886f-cfaf-5606-a074-a631fe46c865'
(
    dataset LowCardinality(String),
    ensembl String,
    gene String,
    sample LowCardinality(String) COMMENT 'Tissue, brain region, cell type, immune cell or cell line',
    tpm Nullable(Float32),
    ptpm Nullable(Float32) COMMENT 'Protein-coding TPM',
    normalized Float32 COMMENT 'nTPM (normalised TPM), or nCPM for single-cell data'
)
ENGINE = MergeTree
ORDER BY (dataset, ensembl, sample)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
