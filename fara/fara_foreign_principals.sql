-- The foreign governments, parties, companies and people that FARA registrants work for. One row
-- per registrant-principal relationship, active and terminated, since 1942: the same principal
-- appears once for every agent it has hired, and the same agent once for every principal.
--
--     SELECT country, count() AS relationships, uniqExact(registration_number) AS agents
--     FROM datasets.fara_foreign_principals WHERE foreign_principal_termination_date IS NULL
--     GROUP BY country ORDER BY relationships DESC LIMIT 20
--
-- `country` is the country or location represented as the registrant reported it, in capitals
-- and in the spelling of the day: USSR, KOSOVA and REPUBLIC OF SOUTH SUDAN all occur. The address is
-- the principal's, not the registrant's.
--
-- US Department of Justice, FARA Unit (efile.fara.gov bulk data), public domain.
ATTACH TABLE datasets.fara_foreign_principals UUID '1926a34e-7ef1-55d5-b14f-6d290036a1c0'
(
    country LowCardinality(String) COMMENT 'Country or location represented, as reported',
    registration_number UInt32 COMMENT 'The registrant (agent); joins fara_registrants',
    foreign_principal String,
    foreign_principal_registration_date Date32 COMMENT 'When the registrant first reported this principal',
    foreign_principal_termination_date Nullable(Date32) COMMENT 'NULL while the relationship is active',
    registrant_name String,
    registrant_date Date32 COMMENT 'The registrant''s own registration date',
    address_1 String COMMENT 'The foreign principal''s address',
    address_2 String,
    city String,
    state LowCardinality(String),
    zip String
)
ENGINE = MergeTree
ORDER BY (country, registration_number, foreign_principal)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
