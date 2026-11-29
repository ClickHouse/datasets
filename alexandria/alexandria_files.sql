-- The ledger of the alexandria table: one row per source file in the current load, with the size and
-- modification time the server reported and the number of entries it gave. The update compares this
-- against the server's directory listings and rebuilds both tables when anything differs.
ATTACH TABLE datasets.alexandria_files UUID 'fcf2ba00-15f7-53af-98db-1caa510d97cb'
(
    file String COMMENT 'Path under https://alexandria.icams.rub.de/data/, e.g. pbe/2025.07.02/alexandria_00000.json.bz2',
    functional LowCardinality(String) COMMENT 'PBE, PBEsol or SCAN',
    dimensionality UInt8 COMMENT '3, 2 or 1',
    size UInt64 COMMENT 'Compressed size in bytes, from the directory listing',
    modified DateTime COMMENT 'Modification time from the directory listing (UTC)',
    entries UInt64 COMMENT 'Rows this file put into the alexandria table (from query_log)',
    loaded_at DateTime COMMENT 'When it was loaded'
)
ENGINE = MergeTree
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
