-- What the insurers' in-network rate files price: one row per in_network element - a billing
-- code and the terms it is negotiated under - per file.
--
-- The negotiated prices are in payer_prices_rates, joined on (file_id, item); the file itself -
-- insurer, edition, URL - is in payer_prices_rate_files. To price a code across insurers, find
-- its items here and fetch their rates through the primary key:
--
--     SELECT ... FROM payer_prices_rates
--     WHERE (file_id, item) IN (SELECT file_id, item FROM payer_prices_items
--                               WHERE billing_code_type = 'CPT' AND billing_code = '70553')
--
-- Values are as the file writes them. bundled_codes and covered_services are the codes a bundled
-- or capitated arrangement covers; extra holds any key that is not in the CMS schema.
ATTACH TABLE datasets.payer_prices_items UUID '6f48cc0a-55eb-5c13-b8f8-2ccfeaf78eac'
(
    file_id UInt64 COMMENT 'payer_prices_rate_files.file_id',
    item UInt32 COMMENT '1-based position of the element in the file''s in_network array',
    negotiation_arrangement LowCardinality(String) COMMENT 'ffs, bundle or capitation',
    name String,
    billing_code_type LowCardinality(String) COMMENT 'CPT, HCPCS, MS-DRG, RC, NDC, ...',
    billing_code_type_version LowCardinality(String),
    billing_code String,
    description String,
    severity_of_illness LowCardinality(String),
    bundled_codes Array(Tuple(billing_code_type String, billing_code_type_version String, billing_code String, description String)),
    covered_services Array(Tuple(billing_code_type String, billing_code_type_version String, billing_code String, description String)),
    rates UInt32 COMMENT 'negotiated_rates elements: rows of payer_prices_rates have rate 1 to this',
    extra Map(String, String) COMMENT 'Keys that are not in the schema, values as compact JSON'
)
ENGINE = MergeTree
ORDER BY (file_id, item)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
