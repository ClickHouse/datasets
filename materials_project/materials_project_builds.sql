-- The load ledger: one row per collection per build loaded.
--
-- `fingerprint` is the MD5 of the collection's live files (path and size, from its Delta log), so a
-- weekly run that finds the same fingerprint as the last row has nothing to do. `source_rows` is the
-- sum of numRecords from the log's own statistics; `loaded_rows` is what the table held after the
-- swap. They differ only where the loader removes source duplicates (robocrys), and `duplicates`
-- says by how many.
ATTACH TABLE datasets.materials_project_builds UUID '1bdca779-34d6-5566-a555-e54d180ea379'
(
    collection LowCardinality(String) COMMENT 'summary, thermo, elasticity, insertion-electrodes, robocrys',
    fingerprint String,
    files Array(String) COMMENT 'The live parquet files that were read',
    bytes UInt64 COMMENT 'Their total size',
    source_rows UInt64,
    duplicates UInt64,
    loaded_rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = MergeTree
ORDER BY (collection, loaded_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
