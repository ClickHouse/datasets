-- The application each granted patent issued from.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_application UUID '7202ad4d-b033-5687-af69-8ba93f56c43b'
(
    application_id String COMMENT 'Series code and serial number',
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    patent_application_type LowCardinality(String),
    filing_date Nullable(Date32) COMMENT 'Null where the source date is impossible: filer and data-entry typos such as 1074-08-14',
    series_code LowCardinality(String),
    rule_47_flag Nullable(Bool) COMMENT 'Filed under 37 CFR 1.47, without the signature of an inventor'
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The application each granted patent issued from. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
