-- Which UniProt release each table holds. One row per (table, release) loaded; tables are replaced
-- on each release, so the newest row per table describes it.
ATTACH TABLE datasets.uniprot_releases UUID '7a417b64-9db6-5dda-99d3-e29ded31bb21'
(
    table_name LowCardinality(String),
    release String COMMENT 'e.g. 2026_04',
    source_rows UInt64 COMMENT 'Entries the release notes or the parser reported',
    rows UInt64 COMMENT 'Rows loaded',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, release)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
