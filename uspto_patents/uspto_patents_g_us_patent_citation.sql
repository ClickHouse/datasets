-- Citations by US patents to earlier US patents: the citation graph.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_us_patent_citation UUID 'dfb1ab46-3dc6-51d2-9d5f-af84321cc42b'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    citation_sequence UInt32,
    citation_patent_id String COMMENT 'The cited patent; joins g_patent.patent_id',
    citation_date Nullable(Date32),
    record_name String,
    wipo_kind LowCardinality(String),
    citation_category LowCardinality(String) COMMENT 'cited by examiner, cited by applicant, cited by other, cited by third party'
)
ENGINE = MergeTree
ORDER BY (patent_id, citation_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Citations by US patents to earlier US patents: the citation graph. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
