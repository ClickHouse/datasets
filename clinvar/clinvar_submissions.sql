-- Every submission to ClinVar: one row per submitted interpretation (SCV), from
-- submission_summary.txt.
--
-- Where clinvar_variants has the aggregate, this has each laboratory's own call, its evidence
-- text, the method, and whether it counts towards the aggregate. Variants whose labs disagree are
-- the interesting ones: "Conflicting classifications of pathogenicity" in clinvar_variants is a
-- GROUP BY variation_id here with more than one clinical_significance.
ATTACH TABLE datasets.clinvar_submissions UUID 'a427d792-791e-5fca-b8d1-cb58cff10b80'
(
    variation_id UInt32,
    scv String COMMENT 'Submission accession with version, e.g. SCV000123456.2',
    submitter LowCardinality(String),
    clinical_significance LowCardinality(String) COMMENT 'This submitter''s germline classification',
    last_evaluated Nullable(Date32),
    description String COMMENT 'The submitter''s evidence summary',
    submitted_phenotype String,
    reported_phenotype String,
    review_status LowCardinality(String),
    collection_method LowCardinality(String) COMMENT 'clinical testing, research, literature only, curation, ...',
    origin_counts String,
    submitted_gene_symbol String,
    explanation_of_interpretation String,
    somatic_clinical_impact String,
    oncogenicity String,
    contributes_to_aggregate Bool
)
ENGINE = MergeTree
ORDER BY (variation_id, scv)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
