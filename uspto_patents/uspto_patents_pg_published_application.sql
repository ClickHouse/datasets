-- One row per pre-grant publication since 2001 (applications are published 18 months after filing).
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_published_application UUID 'ad512e10-4d9f-59d2-a817-75eb1e986e82'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    application_id String,
    filing_date Nullable(Date32),
    patent_type LowCardinality(String),
    filing_type LowCardinality(String),
    published_date Nullable(Date32),
    wipo_kind LowCardinality(String) COMMENT 'A1 first publication, A2 republication, A9 corrected',
    series_code LowCardinality(String),
    application_title String,
    rule_47_flag Nullable(Bool),
    filename LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY pgpub_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'One row per pre-grant publication since 2001 (applications are published 18 months after filing). PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
