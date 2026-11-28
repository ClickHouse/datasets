-- PCT and regional filing data of published applications.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_pct_data UUID '842980f7-49d6-5819-ba5a-e779b6b3eb35'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    published_or_filed_date Nullable(Date32),
    pct_371_date Nullable(Date32),
    pct_102_date Nullable(Date32),
    filed_country LowCardinality(String),
    application_kind LowCardinality(String),
    pct_doc_number String,
    pct_doc_type LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY pgpub_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'PCT and regional filing data of published applications. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
