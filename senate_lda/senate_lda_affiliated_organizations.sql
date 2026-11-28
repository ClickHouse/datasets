-- Affiliated organisations named on filings: organisations other than the client that contribute
-- more than $5,000 a quarter to the lobbying and actively take part in planning or managing it -
-- the members behind a coalition, for example. One row per organisation per filing.
--
--     SELECT name, uniqExact(client_id) AS clients FROM datasets.senate_lda_affiliated_organizations FINAL
--     WHERE filing_year >= 2024 GROUP BY name ORDER BY clients DESC LIMIT 20
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_affiliated_organizations UUID '74e2b707-4142-5e58-9e93-d29f215b140e'
(
    filing_uuid UUID,
    organization_index UInt16,
    filing_year UInt16,
    registrant_id UInt32,
    client_id UInt32,
    name String,
    url String,
    address String COMMENT 'Up to four address lines, joined with commas',
    city String,
    state LowCardinality(String),
    zip String,
    country LowCardinality(String),
    ppb_city String,
    ppb_state LowCardinality(String),
    ppb_country LowCardinality(String),
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid, organization_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
