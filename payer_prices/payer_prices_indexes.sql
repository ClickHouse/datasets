-- Every insurer index document collected: one row per document per edition, with its header.
--
-- UnitedHealthcare publishes one small index per employer - 68,757 of them for 2026-11 - Anthem
-- one 11.5 GB gzipped index for everything, Cigna five in a zip, HCSC one per state, Centene one
-- per product line and employer. This table is also the collector's ledger: a (source, edition)
-- with rows here is complete, and is not collected again. Its rows are written last, after the
-- edition's rows in payer_prices_toc and payer_prices_files.
--
-- A copy of every document as downloaded is kept in the bucket, one tar.zst per source and
-- edition, at raw/payer_prices/<source>/<edition>.tar.zst; raw_key says where.
ATTACH TABLE datasets.payer_prices_indexes UUID '49d1d70e-3e76-55a1-9154-c6df33a9bca1'
(
    source LowCardinality(String),
    edition Date,
    index_id UInt64 COMMENT 'First 8 bytes of SHA-256 of (source, edition, url key)',
    url String COMMENT 'Where the document was fetched, signature included',
    url_key String COMMENT 'The same without its query string',
    member String COMMENT 'The document''s name inside a zip (Cigna); empty otherwise',
    fetched_at DateTime,
    bytes UInt64 COMMENT 'Size as downloaded (compressed, for a .gz)',
    sha256 FixedString(64),
    format LowCardinality(String) COMMENT 'cms_toc (the CMS table-of-contents schema) or aetna_metadata',
    reporting_entity_name String,
    reporting_entity_type String,
    last_updated_on String COMMENT 'As written',
    version String COMMENT 'The schema version the document declares',
    structures UInt32 COMMENT 'reporting_structure entries',
    rows UInt64 COMMENT 'Rows in payer_prices_toc',
    raw_key String COMMENT 'The tar.zst in the bucket that holds this document',
    error String COMMENT 'Why a document could not be read to the end; it then has no rows'
)
ENGINE = MergeTree
ORDER BY (source, edition, index_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
