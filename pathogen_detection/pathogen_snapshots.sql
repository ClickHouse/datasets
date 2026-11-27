-- Which build of each organism group a load came from. Both tables are replaced whole on each
-- load; the newest row per (table, group) describes what is in them.
ATTACH TABLE datasets.pathogen_snapshots UUID '9ae64cc0-a5fd-5df1-99a6-b717dfb43f76'
(
    table_name LowCardinality(String),
    organism_group LowCardinality(String),
    pdg String,
    source_rows UInt64 COMMENT 'Data lines of the file, counted on their own pass',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, organism_group, loaded_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
