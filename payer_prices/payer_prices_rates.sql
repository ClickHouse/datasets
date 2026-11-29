-- Every negotiated price in the insurers' in-network rate files: one row per price, per
-- negotiated_rates element, per item, per file.
--
-- A price applies to the provider groups listed in provider_groups: ids into payer_prices_providers
-- on (file_id, provider_group_id), where each group is a set of NPIs billing under one TIN. The
-- price is stored once, however many providers it covers; the per-NPI view is a join and an
-- arrayJoin away (see the README). An id of 2^62 or more is a group the file gave inline rather
-- than by reference; one of 2^63 or more is an id that was not an integer, hashed.
--
-- negotiated_type says what negotiated_rate is: a dollar amount (negotiated, fee schedule,
-- derived), a percentage of billed charges (percentage), or a per diem. A rate that was not a
-- number is NULL here and its text is in extra. expiration_date is as written; 9999-12-31 is the
-- schema's "does not expire".
ATTACH TABLE datasets.payer_prices_rates UUID '68ed7845-f669-5400-9705-2f75199b396b'
(
    file_id UInt64,
    item UInt32 COMMENT 'payer_prices_items.item',
    rate UInt32 COMMENT '1-based position of the negotiated_rates element in the item',
    price UInt32 COMMENT '0-based position of the price in the element''s negotiated_prices',
    provider_groups Array(UInt64) COMMENT 'payer_prices_providers.provider_group_id of every group the price applies to',
    negotiated_type LowCardinality(String),
    negotiated_rate Nullable(Float64),
    expiration_date LowCardinality(String),
    service_code Array(LowCardinality(String)) COMMENT 'CMS place-of-service codes',
    billing_class LowCardinality(String) COMMENT 'professional or institutional',
    setting LowCardinality(String),
    billing_code_modifier Array(LowCardinality(String)),
    additional_information String,
    extra Map(String, String) COMMENT 'Keys not in the schema; the element''s own are on its first price'
)
ENGINE = MergeTree
ORDER BY (file_id, item, rate, price)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
