-- The economies, and which of them are not countries.
--
-- 265 rows: 217 countries and territories, and 48 aggregates. THE AGGREGATES ARE THE REASON THIS
-- Table matters. 'WLD' (World), 'EUU' (European Union), 'LIC' (Low income), 'SSF' (Sub-Saharan
-- Africa) and 44 others are published through the same API, in the same files, with the same
-- shape as Belgium - and every one of them is a sum over countries that are also present. A query
-- that aggregates across country_code without excluding them counts most of the world four or
-- five times.
--
-- The World Bank's own rule is that an aggregate has no Region, so is_aggregate is derived from
-- that rather than from a list anyone has to maintain. It is checked both ways: the monitor
-- asserts 'WLD' is an aggregate and 'BEL' is not, and that no economy has an income group but no
-- region.
--
--     -- Population by region in 2023, counting each country exactly once.
--     SELECT c.region, sum(w.value) AS people
--     FROM datasets.world_bank_wdi AS w
--     INNER JOIN datasets.world_bank_wdi_countries AS c USING (country_code)
--     WHERE w.indicator_code = 'SP.POP.TOTL' AND w.year = 2023 AND NOT c.is_aggregate
--     GROUP BY c.region ORDER BY people DESC
--
-- The remaining columns are the World Bank's metadata about how a country's statistics are made -
-- which national accounts base year it uses, when it last ran a census, whether vital
-- registration is complete. For most uses they are footnotes; for anyone asking why two countries
-- disagree, they are the answer.
ATTACH TABLE datasets.world_bank_wdi_countries UUID '86c40050-57a4-5c0a-90f7-c5d84c8cc06a'
(
    country_code LowCardinality(String),        -- the key used throughout; 'ABW', 'WLD', 'ZWE'
    -- TRUE for the 48 regional, income and lending aggregates. Derived: the World Bank leaves
    -- Region empty for exactly these and fills it for every real economy.
    is_aggregate Bool,
    short_name String,                          -- 'Aruba'
    table_name String,                          -- 'Aruba'; differs from short_name for a handful
    long_name String,                           -- 'Aruba', 'Republic of Korea'
    iso2_code LowCardinality(String),           -- 2-alpha; empty for most aggregates
    currency_unit LowCardinality(String),
    region LowCardinality(String),              -- empty exactly when is_aggregate
    income_group LowCardinality(String),        -- 'High income', ...; empty for aggregates and Venezuela
    lending_category LowCardinality(String),    -- 'IDA', 'IBRD', 'Blend'; empty for non-borrowers
    other_groups LowCardinality(String),        -- 'HIPC', 'Euro area', both, or empty
    special_notes String,
    -- How the country's statistics are produced. Strings as published, including the empty ones:
    -- "this country does not report a national accounts base year" is a fact about the country.
    national_accounts_base_year String,
    national_accounts_reference_year String,
    sna_price_valuation LowCardinality(String),
    system_of_national_accounts LowCardinality(String),
    alternative_conversion_factor String,
    ppp_survey_year String,
    balance_of_payments_manual LowCardinality(String),
    external_debt_reporting_status LowCardinality(String),
    system_of_trade LowCardinality(String),
    government_accounting_concept LowCardinality(String),
    imf_data_dissemination_standard LowCardinality(String),
    latest_population_census String,
    latest_household_survey String,
    source_of_income_and_expenditure_data String,
    vital_registration_complete LowCardinality(String),
    latest_agricultural_census String,
    latest_industrial_data String,
    latest_trade_data String,
    latest_water_withdrawal_data String
)
ENGINE = MergeTree
-- No PARTITION BY. 265 rows.
ORDER BY country_code
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
