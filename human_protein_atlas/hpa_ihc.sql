-- Protein expression in normal human tissues from immunohistochemistry: one row per (gene, tissue,
-- cell type), with the staining level the Atlas's pathologists scored and how reliable the
-- antibody evidence is. From normal_ihc_data.tsv.
ATTACH TABLE datasets.hpa_ihc UUID '87bf06bb-7c30-5018-95bc-9b93b6979fb1'
(
    ensembl String,
    gene String,
    tissue LowCardinality(String),
    ihc_tissue LowCardinality(String) COMMENT 'The tissue name as used for the IHC samples',
    cell_type LowCardinality(String),
    level LowCardinality(String) COMMENT 'High, Medium, Low, Not detected (or Ascending/Descending for some)',
    reliability LowCardinality(String) COMMENT 'Enhanced, Supported, Approved, Uncertain'
)
ENGINE = MergeTree
ORDER BY (ensembl, tissue, cell_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
