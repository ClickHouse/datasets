-- Foreign entities named on filings: organisations abroad that own 20% or more of the client,
-- control or supervise its lobbying, or have a direct interest in its outcome. One row per entity
-- per filing, with the country, and the ownership share or contribution where reported.
--
--     SELECT country, count() FROM datasets.senate_lda_foreign_entities FINAL
--     WHERE filing_year = 2025 GROUP BY country ORDER BY 2 DESC LIMIT 10
--
-- Senate Office of Public Records (lda.gov), public domain; see senate_lda_filings.
ATTACH TABLE datasets.senate_lda_foreign_entities UUID '95aff727-e12e-5415-8991-ea4c65894961'
(
    filing_uuid UUID,
    entity_index UInt16,
    filing_year UInt16,
    registrant_id UInt32,
    client_id UInt32,
    name String,
    contribution Nullable(Decimal(18, 2)) COMMENT 'Contribution to the lobbying, US dollars',
    ownership_percentage Nullable(Decimal(18, 2)) COMMENT 'Share of the client owned, per cent',
    address String,
    city String,
    state LowCardinality(String),
    country LowCardinality(String) COMMENT 'ISO 3166 alpha-2',
    ppb_city String,
    ppb_state LowCardinality(String),
    ppb_country LowCardinality(String),
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY (filing_year, filing_uuid, entity_index)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
