-- Citations by US patents to foreign patent documents.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_foreign_citation UUID 'a2e24d23-e7b1-5ff5-a56d-4243c81c5fcb'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    citation_sequence UInt32,
    citation_application_id String,
    citation_date Nullable(Date32),
    citation_category LowCardinality(String) COMMENT 'cited by examiner, cited by applicant, ...',
    citation_country LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, citation_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Citations by US patents to foreign patent documents. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
