-- Every in-network rate file loaded: one row per file per source and edition, with its header and
-- how many rows it gave. The ledger of the rate loader, written after the file's rows.
--
-- file_id is what payer_prices_items, payer_prices_rates and payer_prices_providers carry. A file
-- is loaded once per edition it is listed in - every edition is a full snapshot - so the same URL
-- in two months is two file_ids. A file that could not be read to the end (a truncated download,
-- invalid JSON) has its error here and no rows.
ATTACH TABLE datasets.payer_prices_rate_files UUID 'e947d8ac-0e1a-5de1-bd01-df4e76ee5dac'
(
    source LowCardinality(String),
    edition Date,
    file_key String COMMENT 'payer_prices_files.file_key',
    file_id UInt64 COMMENT 'First 8 bytes of SHA-256 of (source, edition, file_key)',
    file_name String,
    bytes UInt64 COMMENT 'Downloaded, as served (compressed)',
    json_bytes UInt64 COMMENT 'The JSON, uncompressed',
    sha256 FixedString(64) COMMENT 'Of the download',
    reporting_entity_name String,
    reporting_entity_type String,
    plan_name String,
    plan_id_type String,
    plan_id String,
    plan_market_type String,
    last_updated_on String,
    version String,
    header_extra Map(String, String),
    items UInt64,
    rates UInt64 COMMENT 'negotiated_rates elements',
    prices UInt64 COMMENT 'Rows in payer_prices_rates',
    provider_groups UInt64 COMMENT 'Rows in payer_prices_providers',
    provider_references UInt64,
    error String,
    seconds Float32,
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (source, edition, file_key)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
