-- Which RNAcentral release each table holds; release_notes.txt states the counts the loads are
-- checked against. Tables are replaced per release.
ATTACH TABLE datasets.rnacentral_releases UUID '1996daa9-d3ca-5483-a409-c0265a94922d'
(
    table_name LowCardinality(String),
    release UInt16,
    source_rows UInt64,
    rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, release)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
