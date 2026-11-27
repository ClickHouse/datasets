-- Every object the Sequence Read Archive has ever issued an accession for: submissions, studies,
-- samples, experiments, runs and analyses, live or suppressed or withdrawn, public or controlled.
--
-- One row per accession, from NCBI's SRA_Accessions.tab. Where sra_runs is the rich view of what
-- is public now, this is the ledger of everything - which is how to count what was withdrawn, what
-- sits behind dbGaP controlled access, and what replaced what.
ATTACH TABLE datasets.sra_accessions UUID '5cfb2fd8-4d0b-503f-bee5-b5f0c63b76ec'
(
    type LowCardinality(String) COMMENT 'SUBMISSION, STUDY, SAMPLE, EXPERIMENT, RUN or ANALYSIS',
    accession String,
    submission String,
    status LowCardinality(String) COMMENT 'live, suppressed, unpublished or withdrawn',
    visibility LowCardinality(String) COMMENT 'public or controlled_access',
    updated Nullable(DateTime),
    published Nullable(DateTime),
    received Nullable(DateTime),
    center LowCardinality(String),
    alias String COMMENT 'The submitter''s own name for the object',
    experiment String,
    sample String,
    study String,
    loaded Nullable(UInt8) COMMENT 'For runs: whether the data is loaded into the archive',
    spots Nullable(UInt64) COMMENT 'For runs: number of reads (spots)',
    bases Nullable(UInt64) COMMENT 'For runs: number of bases',
    md5sum String COMMENT 'MD5 of the object''s metadata XML',
    biosample String,
    bioproject String,
    replaced_by String COMMENT 'Accession that superseded this one, if any'
)
ENGINE = MergeTree
ORDER BY (type, accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
