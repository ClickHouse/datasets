-- The patents and applications each recorded assignment covers.
--
-- USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).
ATTACH TABLE datasets.uspto_patents_assignment_documentid UUID 'cf6c5541-cb08-5c98-8867-ec9e63b153a4'
(
    rf_id UInt64 COMMENT 'Reel and frame of the recorded document, reel_no * 10000 + frame_no; joins the assignment tables',
    title String,
    lang LowCardinality(String),
    appno_doc_num String COMMENT 'Application number',
    appno_date Nullable(Date32),
    appno_country LowCardinality(String),
    pgpub_doc_num String COMMENT 'Pre-grant publication number',
    pgpub_date Nullable(Date32),
    pgpub_country LowCardinality(String),
    grant_doc_num String COMMENT 'Patent number; joins uspto_patents_g_patent.patent_id',
    grant_date Nullable(Date32),
    grant_country LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (rf_id, grant_doc_num, appno_doc_num)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The patents and applications each recorded assignment covers. USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).';
