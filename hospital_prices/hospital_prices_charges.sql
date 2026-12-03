-- Every standard charge in every hospital price transparency file we could fetch: one row per
-- item or service, setting, payer and plan, in the CMS "tall" layout whichever layout the hospital
-- published.
--
-- Since 2021 every licensed hospital in the United States has had to publish, in one
-- machine-readable file, its standard charges for everything it provides (45 CFR 180.50): the
-- gross charge off the chargemaster, the discounted cash price, the negotiated rate with each
-- payer and plan, and the lowest and highest of those. Since July 2024 the file has to follow a
-- CMS template - CSV in a "tall" or a "wide" layout, or JSON - and since 2026 version 3.0 of it,
-- which adds the allowed-amount statistics (median, 10th and 90th percentile, count) for rates
-- that are not a fixed dollar figure.
--
-- The three layouts are one table here. A wide CSV line, which carries every payer and plan side
-- by side, becomes one row per payer and plan that has any value; a JSON payers_information entry
-- is one row; a tall CSV line is one row. A line or charge with no payer at all still gives one
-- row, with payer_name and plan_name empty, so the gross and cash prices of items nobody
-- negotiates are kept. record_type 'modifier' rows are the JSON files' modifier_information: how
-- a modifier code (in `modifiers`) changes what a payer pays, described in
-- additional_payer_notes.
--
-- Values are as the hospital wrote them. Nothing is converted between units or meanings:
-- negotiated_percentage is 60 in one file and 0.6 in another for the same 60%, count is text
-- because the template allows "1 through 10", methodology is lower-cased and otherwise free.
-- 999999999 in a dollar column is a placeholder some hospitals use for "see the algorithm".
-- Nothing is dropped either: a column that is not a CMS one, and the text of a number that would
-- not parse, are kept in `extra` under their original header.
--
-- Every version of a file we have fetched is here, not just the current one: a hospital that
-- republishes adds a new file_id, and the old rows stay. hospital_prices_files says which
-- file_id is which, when it was fetched and from where; for the current prices only, keep the
-- newest file_id of each URL, as the README shows.
--
-- Sorted by code, because the question this table is for is "what does this cost across
-- hospitals": `WHERE code_type = 'CPT' AND code = '70553'` reads one contiguous run. A single
-- hospital's file is found through the bloom filter on file_id.
ATTACH TABLE datasets.hospital_prices_charges UUID 'b816748f-873e-5bf9-ac04-b4cde94c9a74'
(
    file_id UInt64 COMMENT 'The file this row came from: hospital_prices_files.file_id',
    hospital_name LowCardinality(String) COMMENT 'hospital_name from the file header, as written',
    state LowCardinality(String) COMMENT 'The state of the hospital license in the file header; empty if it gives none',
    last_updated_on Date COMMENT 'When the hospital says it last updated the file; 1970-01-01 if missing or unreadable',
    line UInt64 COMMENT 'The CSV line, or the 1-based position of the JSON item, the row came from',
    record_type LowCardinality(String) COMMENT 'charge, or modifier for JSON modifier_information',
    description String,
    code String COMMENT 'The code the row is filed under: CPT or HCPCS first, then DRGs, then the rest, the hospital''s own CDM number last',
    code_type LowCardinality(String) COMMENT 'Its type, upper-cased: CPT, HCPCS, MS-DRG, APR-DRG, RC, CDM, NDC, ...',
    codes Map(LowCardinality(String), String) COMMENT 'Every code on the line, type to code: codes[''CPT''], codes[''RC'']',
    modifiers String COMMENT 'Modifier codes, as written (the CSV joins several with |)',
    setting LowCardinality(String) COMMENT 'inpatient, outpatient or both',
    billing_class LowCardinality(String) COMMENT 'facility or professional: a 2.x element many 3.0 files still carry',
    drug_unit Nullable(Float64) COMMENT 'drug_unit_of_measurement',
    drug_type LowCardinality(String) COMMENT 'drug_type_of_measurement: GR, ML, ME, UN, F2, GM or EA',
    gross_charge Nullable(Float64) COMMENT 'The chargemaster price',
    discounted_cash Nullable(Float64) COMMENT 'The price for paying cash',
    minimum Nullable(Float64) COMMENT 'The lowest negotiated charge for the item across all payers',
    maximum Nullable(Float64) COMMENT 'The highest negotiated charge for the item across all payers',
    payer_name LowCardinality(String),
    plan_name LowCardinality(String),
    negotiated_dollar Nullable(Float64),
    negotiated_percentage Nullable(Float64) COMMENT 'As written: 60 or 0.6 can both mean 60%',
    negotiated_algorithm String,
    methodology LowCardinality(String) COMMENT 'case rate, fee schedule, percent of total billed charges, per diem or other',
    estimated_amount Nullable(Float64) COMMENT 'Version 2.x only: the estimated allowed amount',
    median_amount Nullable(Float64) COMMENT 'Version 3.0: the median allowed amount',
    percentile_10 Nullable(Float64) COMMENT 'Version 3.0: the 10th percentile allowed amount',
    percentile_90 Nullable(Float64) COMMENT 'Version 3.0: the 90th percentile allowed amount',
    count String COMMENT 'Version 3.0: how many claims the allowed amounts are from; text, because "1 through 10" is allowed',
    additional_generic_notes String,
    additional_payer_notes String,
    extra Map(String, String) COMMENT 'Columns or keys that are not in the CMS template, and numbers that did not parse, by original name',
    INDEX file_id_bloom file_id TYPE bloom_filter GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (code_type, code, state, file_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
