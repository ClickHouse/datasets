-- The Human Protein Atlas gene summary: one row per human protein-coding gene, with the Atlas's
-- classification of where it is expressed (tissues, single cell types, brain, blood, cancers),
-- its protein evidence, and its subcellular location. From proteinatlas.json.gz; `doc` is the full
-- record, the other columns the fields most queries need.
ATTACH TABLE datasets.hpa_genes UUID '8ff399c4-1af3-51d8-b1d0-ceeaaddfdffb'
(
    ensembl String COMMENT 'Ensembl gene id, ENSG...',
    gene String COMMENT 'Gene symbol',
    gene_synonyms Array(String),
    description String,
    uniprot Array(String),
    chromosome LowCardinality(String),
    position String COMMENT 'start-end on GRCh38',
    protein_class Array(LowCardinality(String)),
    biological_process Array(String),
    molecular_function Array(String),
    disease_involvement Array(String),
    evidence LowCardinality(String),
    rna_tissue_specificity LowCardinality(String) COMMENT 'Tissue enriched, Group enriched, Tissue enhanced, Low tissue specificity, Not detected',
    rna_tissue_distribution LowCardinality(String),
    rna_tissue_specific_ntpm Map(String, Float32) COMMENT 'Tissues the gene is enriched or enhanced in, with nTPM',
    rna_single_cell_type_specificity LowCardinality(String),
    rna_single_cell_type_specific_ncpm Map(String, Float32),
    subcellular_location Array(String),
    doc String CODEC(ZSTD(3)) COMMENT 'The complete JSON record for the gene'
)
ENGINE = MergeTree
ORDER BY ensembl
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
