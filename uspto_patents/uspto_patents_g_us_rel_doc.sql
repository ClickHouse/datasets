-- US related documents: parents, children, continuations, reissues.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_us_rel_doc UUID 'cbab1361-2ac5-57da-92d9-ab0510ef37c4'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    related_doc_number String,
    published_country LowCardinality(String),
    related_doc_type LowCardinality(String),
    related_doc_kind LowCardinality(String),
    related_doc_published_date Nullable(Date32),
    related_doc_status LowCardinality(String),
    related_doc_sequence UInt32,
    wipo_kind LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, related_doc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'US related documents: parents, children, continuations, reissues. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
