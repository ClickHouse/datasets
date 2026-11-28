-- One row per OpenSanctions build: the default collection version loaded, the entity and target
-- counts its index.json states, and the rows each table received. Written after all three tables
-- are swapped in, so a crash costs a repeated build, never a double count; the newest row
-- matches the tables.
ATTACH TABLE datasets.opensanctions_builds UUID 'b2fe83b8-f7d7-5c6b-bf90-7f88de25e03d'
(
    version String COMMENT 'e.g. 20261128185435-fje',
    stated_entities UInt64 COMMENT 'entity_count in the index',
    stated_targets UInt64 COMMENT 'target_count in the index',
    statements UInt64,
    entities UInt64,
    datasets UInt64,
    statements_bytes UInt64,
    entities_bytes UInt64,
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY loaded_at
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
