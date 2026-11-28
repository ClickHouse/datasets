-- Citations by US patents to US pre-grant publications.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_us_application_citation UUID 'bd00af73-008c-5544-ad78-8ed32313b879'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    citation_sequence UInt32,
    citation_document_number String,
    citation_date Nullable(Date32),
    record_name String,
    wipo_kind LowCardinality(String),
    citation_category LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, citation_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Citations by US patents to US pre-grant publications. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
