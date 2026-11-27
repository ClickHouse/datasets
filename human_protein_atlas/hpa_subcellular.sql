-- Where in the cell each protein is, from the Atlas's immunofluorescence imaging of cell lines:
-- one row per gene, from subcellular_location.tsv. Locations are the Atlas's 35 organelle and
-- structure classes (Nucleoplasm, Cytosol, Mitochondria, Plasma membrane, ...).
ATTACH TABLE datasets.hpa_subcellular UUID 'a1d3d5f0-56d1-54de-9236-82550ba77440'
(
    ensembl String,
    gene String,
    reliability LowCardinality(String),
    main_location Array(LowCardinality(String)),
    additional_location Array(LowCardinality(String)),
    extracellular_location Array(LowCardinality(String)),
    enhanced Array(LowCardinality(String)),
    supported Array(LowCardinality(String)),
    approved Array(LowCardinality(String)),
    uncertain Array(LowCardinality(String)),
    single_cell_variation_intensity Array(LowCardinality(String)),
    single_cell_variation_spatial Array(LowCardinality(String)),
    cell_cycle_dependency Array(LowCardinality(String)),
    go_ids Array(String) COMMENT 'GO terms of the locations, "name (GO:id)"'
)
ENGINE = MergeTree
ORDER BY ensembl
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
