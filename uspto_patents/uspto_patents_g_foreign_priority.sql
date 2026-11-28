-- Foreign applications whose priority a patent claims.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_foreign_priority UUID 'b9b445cd-1fe8-5e6e-95a6-6578351deaa5'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    priority_claim_sequence UInt32,
    priority_claim_kind LowCardinality(String),
    foreign_application_id String,
    filing_date Nullable(Date32),
    foreign_country_filed LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, priority_claim_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Foreign applications whose priority a patent claims. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
