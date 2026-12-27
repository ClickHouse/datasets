-- openFDA research/covidmirnaandproteomics: every microRNA and protein measured in blood of COVID-19 patients.
ATTACH TABLE datasets.openfda_covid_omics UUID '0ed3ddff-9369-5234-b147-0a00877e1e9d'
(
    sample_id LowCardinality(String),
    severity LowCardinality(String) COMMENT 'Severity of the disease of the donor',
    sex LowCardinality(String),
    age LowCardinality(String),
    qc_control LowCardinality(String) COMMENT 'Actual sample, or what kind of control',
    positive_control Nullable(Int64) COMMENT 'Reading of the positive control of the sample',
    kind LowCardinality(String) COMMENT 'mirna, housekeeping_gene, plant_gene (both are controls) or protein',
    name LowCardinality(String) COMMENT 'Name of the microRNA or the gene, or symbol of the protein',
    uniprot_id LowCardinality(String) COMMENT 'Of a protein',
    olink_id LowCardinality(String) COMMENT 'Of a protein, the assay',
    raw_value Nullable(Int64) COMMENT 'Reads. Not published for proteins',
    value Nullable(Float64) COMMENT 'Normalized: log2 for microRNA, NPX for proteins. Not published for plant genes'
)
ENGINE = MergeTree
ORDER BY (kind, name, sample_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
