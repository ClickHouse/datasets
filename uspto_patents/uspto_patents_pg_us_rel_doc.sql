-- US related documents of each publication.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_us_rel_doc UUID '012b4a15-c9d4-5072-82e5-d8669e1a18cb'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    related_doc_number String,
    published_country LowCardinality(String),
    related_doc_type LowCardinality(String),
    related_doc_kind LowCardinality(String),
    related_doc_published_date Nullable(Date32),
    related_doc_sequence UInt32
)
ENGINE = MergeTree
ORDER BY (pgpub_id, related_doc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'US related documents of each publication. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
