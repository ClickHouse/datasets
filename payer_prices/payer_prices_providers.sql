-- The provider groups of every in-network rate file: one row per group, every NPI and the TIN it
-- bills under.
--
-- A provider_references element of a file has an id and one or more groups, each a list of NPIs
-- (National Provider Identifiers: one per clinician or organisation) and one TIN (the tax id
-- they bill under: an EIN, or an NPI for a sole practitioner). Rates point to the id; group_index
-- tells the groups of one id apart. Groups a file gives inline, inside a rate, have ids of 2^62
-- and up and inline = 1. A reference whose groups are in a separate file has location set and
-- no NPIs; that file is not fetched yet.
--
-- NPIs are numbers; anything in an npi list that is not one is kept in npi_other.
ATTACH TABLE datasets.payer_prices_providers UUID '29a86b46-ca57-5811-a7b7-609a3dbe0cdb'
(
    file_id UInt64,
    provider_group_id UInt64,
    group_index UInt32,
    npi Array(UInt64),
    npi_other Array(String),
    tin_type LowCardinality(String) COMMENT 'ein or npi',
    tin_value String,
    location String COMMENT 'For a reference whose groups are in a separate file: its URL',
    inline UInt8 COMMENT '1 for a group given inside a negotiated_rates element',
    extra Map(String, String)
)
ENGINE = MergeTree
ORDER BY (file_id, provider_group_id, group_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
