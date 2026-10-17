-- What every PUMS variable means, and which vintages have it. Taken from the Census Bureau's own
-- machine-readable data dictionary rather than written here.
--
-- 541 variables across the two record types, and they drift: ST became STATE in 2023, RELP became
-- RELSHIPP in 2019, JWTR became JWTRNS, ACCESS became ACCESSINET, MLPI and MLPK merged into
-- MLPIK. This table is how you find out which of those a vintage has before writing a query
-- against it.
--
--     SELECT name, description FROM datasets.acs_pums_variables
--     WHERE vintage = 2024 AND record_type = 'person' AND name LIKE 'J%'
ATTACH TABLE datasets.acs_pums_variables UUID '87ca6027-bac9-5370-9713-5c2a6e2a8c24'
(
    vintage UInt16,
    period LowCardinality(String),
    record_type LowCardinality(String),         -- 'person' or 'household'
    name LowCardinality(String),
    -- 'C' character or 'N' numeric, as the Bureau classifies it. A few variables are C in one
    -- vintage and N in another - SPORDER is the notable one - which is why the column that holds
    -- them is typed from the union rather than from any single year.
    kind LowCardinality(String),
    length UInt8,
    description String,
    checked_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(checked_at)
ORDER BY (vintage, period, record_type, name)
SETTINGS disk = 'acs_pums', refresh_parts_interval = 86400;
