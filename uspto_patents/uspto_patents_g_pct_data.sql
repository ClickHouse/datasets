-- PCT and regional filing data.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_pct_data UUID '46803838-8a8c-5dd7-87cc-aa7d972a3514'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    published_or_filed_date Nullable(Date32),
    pct_371_date Nullable(Date32),
    pct_102_date Nullable(Date32),
    filed_country LowCardinality(String),
    application_kind LowCardinality(String),
    pct_doc_number String,
    pct_doc_type LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'PCT and regional filing data. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
