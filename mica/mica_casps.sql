-- The crypto-asset service providers authorised under MiCA: ESMA's interim register.
--
-- A company can hold several authorisations, each with services and countries of its own, and then has a
-- row for each.
ATTACH TABLE datasets.mica_casps UUID '4bc2f35d-7b5a-5446-b06d-86c8d54e1f00'
(
    snapshot_date Date COMMENT 'When the register was downloaded. Every day is kept: take the last one for the current state',
    lei String COMMENT 'Legal Entity Identifier; joins gleif_lei',
    name String,
    commercial_name String,
    home_country LowCardinality(String) COMMENT 'Member state that authorised it',
    authority LowCardinality(String) COMMENT 'The national supervisor',
    address String,
    website String,
    platform_website String,
    authorised Nullable(Date),
    authorisation_ended Nullable(Date),
    services Array(LowCardinality(String)) COMMENT 'Letters of MiCA Article 3(1)(16): b is the operation of a trading platform',
    countries Array(LowCardinality(String)) COMMENT 'Where the services may be offered',
    comments String,
    legal_basis LowCardinality(String),
    last_update Nullable(Date)
)
ENGINE = ReplacingMergeTree
ORDER BY (snapshot_date, home_country, name, lei, services)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600
COMMENT 'Crypto-asset service providers authorised under MiCA. Source: ESMA interim MiCA register.';
