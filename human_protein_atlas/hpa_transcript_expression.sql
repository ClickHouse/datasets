-- Transcript-level RNA expression in every HPA tissue sample: one row per (transcript, sample),
-- unpivoted from transcript_rna_tissue.tsv, whose columns are TPM / est_counts / nTPM per sample.
ATTACH TABLE datasets.hpa_transcript_expression UUID '9b2877b3-31a0-5af9-84c3-ebbc426c1cc7'
(
    ensembl String COMMENT 'Ensembl gene id',
    transcript String COMMENT 'Ensembl transcript id, ENST...',
    tissue LowCardinality(String),
    sample_id UInt32 COMMENT 'HPA tissue sample number',
    tpm Float32,
    est_counts Float32,
    ntpm Float32
)
ENGINE = MergeTree
ORDER BY (ensembl, transcript, tissue, sample_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
