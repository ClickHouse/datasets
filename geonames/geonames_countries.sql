-- One row per country: codes, capital, area, population, currency, languages, neighbours.
--
-- The small table that makes the big one readable, and a usable country reference in its own
-- right - it carries the ISO alpha-2, alpha-3 and numeric codes together, which is the join
-- nobody wants to maintain by hand.
--
--     SELECT country_name, capital, population, area_sqkm, languages
--     FROM datasets.geonames_countries WHERE iso3 = 'JPN'
--
-- `geonameid` points at the country's own row in geonames, which is where its coordinates and
-- its place in geonames_hierarchy are.
ATTACH TABLE datasets.geonames_countries UUID 'd4434182-8588-55be-a215-099491dc943e'
(
    iso LowCardinality(String),                 -- alpha-2; joins geonames.country_code
    iso3 LowCardinality(String),                -- joins world_bank_wdi.country_code
    iso_numeric UInt16,
    fips LowCardinality(String),
    country_name String,
    capital String,
    area_sqkm Float64,
    population UInt64,
    continent LowCardinality(String),           -- AF AN AS EU NA OC SA
    tld LowCardinality(String),
    currency_code LowCardinality(String),
    currency_name LowCardinality(String),
    phone String,
    postal_code_format String,
    postal_code_regex String,
    languages String,                           -- comma-separated IETF-ish tags
    geonameid UInt32,                           -- the country's own row in geonames
    neighbours String,                          -- comma-separated alpha-2
    equivalent_fips_code String
)
ENGINE = MergeTree
-- No PARTITION BY. ~250 rows.
ORDER BY iso
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
