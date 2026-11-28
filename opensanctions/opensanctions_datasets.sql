-- The catalogue of OpenSanctions' sources and collections: about 470 source datasets (each a
-- sanctions list, a PEP register, a wanted list, a company registry extract) and the collections
-- that group them, with publisher, coverage, update frequency and how many entities each
-- contributes.
--
--     SELECT name, title, publisher, publisher_country, target_count
--     FROM datasets.opensanctions_datasets WHERE has(tags, 'list.sanction') ORDER BY target_count DESC
--
-- name is what opensanctions_statements.dataset and opensanctions_entities.datasets refer to.
-- Rebuilt with the other two tables, from the catalogue current at the time; build_version is the
-- default collection's version the statements and entities came from.
--
-- OpenSanctions, CC BY-NC 4.0; see opensanctions/LICENSE-opensanctions.txt.
ATTACH TABLE datasets.opensanctions_datasets UUID '5774f373-a4a6-5cbb-ad54-f3ebc2719c6e'
(
    name String,
    type LowCardinality(String) COMMENT 'source, collection, or external (an enrichment source)',
    title String,
    summary String,
    description String,
    url String COMMENT 'The publisher''s page for the list',
    publisher String,
    publisher_name_en String,
    publisher_acronym String,
    publisher_url String,
    publisher_country LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2, upper case; ZZ for international bodies',
    publisher_official Bool COMMENT 'Published by a government or intergovernmental body',
    source_url String COMMENT 'The file OpenSanctions crawls',
    source_format LowCardinality(String),
    tags Array(LowCardinality(String)) COMMENT 'list.sanction, list.pep, list.wanted, sector.maritime, ...',
    collections Array(LowCardinality(String)) COMMENT 'Collections the dataset is part of: default, sanctions, peps, ...',
    datasets Array(String) COMMENT 'For a collection, its member datasets',
    coverage_start Nullable(Date32),
    coverage_end Nullable(Date32) COMMENT 'Set for a source that is no longer updated',
    coverage_frequency LowCardinality(String) COMMENT 'daily, weekly, monthly, never, unknown, ...',
    coverage_countries Array(LowCardinality(String)),
    entity_count UInt64,
    target_count UInt64,
    thing_count UInt64 COMMENT 'Entities that are things (people, companies, vessels) rather than relationships',
    updated_at Nullable(DateTime('UTC')),
    last_change Nullable(DateTime('UTC')),
    version String,
    result LowCardinality(String) COMMENT 'Outcome of the last crawl: success, failure',
    issue_count UInt32,
    deprecated Bool,
    hidden Bool,
    disabled Bool,
    build_version LowCardinality(String) COMMENT 'The default collection version loaded with this catalogue'
)
ENGINE = MergeTree
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
