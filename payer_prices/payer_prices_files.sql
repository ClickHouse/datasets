-- Every distinct rate file the indexes point to, per source and edition, and how big it is.
--
-- The rate files themselves are what the later phases load; this is their catalogue. The size is
-- what the insurer's own listing states where it has one (UnitedHealthcare's API lists every
-- blob with its size), and otherwise what a HEAD request answered. Sizes are compressed, as
-- served: 2026-11 measured 96.6 TB for UnitedHealthcare's 7,547 in-network files and 13.8 TB for
-- Aetna's.
--
-- UnitedHealthcare's listing also names files no index points to - its prescription drug files -
-- and they are here with file_type 'prescription_drugs'.
ATTACH TABLE datasets.payer_prices_files UUID '41620ed8-b765-548f-b797-5717bba3d58f'
(
    source LowCardinality(String),
    edition Date,
    file_key String COMMENT 'URL without its query string; payer_prices_toc.file_key',
    file_name String,
    file_type LowCardinality(String) COMMENT 'in_network, allowed_amount or prescription_drugs',
    referenced UInt32 COMMENT 'Rows in payer_prices_toc that point to it this edition',
    bytes Nullable(UInt64) COMMENT 'Size as served; NULL if neither the listing nor a HEAD said',
    etag String,
    last_modified Nullable(DateTime),
    http_status UInt16 COMMENT 'Of the HEAD request; 0 when the size came from the listing',
    size_source LowCardinality(String) COMMENT 'listing or head',
    download_url String COMMENT 'A URL that downloads it: for a signed link, one of its signed forms (it expires, for Anthem after about a month)'
)
ENGINE = MergeTree
ORDER BY (source, edition, file_key)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
