-- Foreign applications whose priority a published application claims.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_foreign_priority UUID '3397bc72-0b06-5106-ae7c-b16e0c86d611'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    priority_claim_sequence UInt32,
    priority_claim_kind LowCardinality(String),
    foreign_application_id String,
    filing_date Nullable(Date32),
    foreign_country_filed LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (pgpub_id, priority_claim_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Foreign applications whose priority a published application claims. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
