-- The ledger of the oqmd tables: one row per table of the current load, with the release (the dump's file
-- name, size, ETag and modification time on static.oqmd.org) and the rows the table received. The update
-- compares the newest release on oqmd.org/download with this and reloads everything when it differs.
ATTACH TABLE datasets.oqmd_loads UUID '98024b44-f3de-5399-8592-1af74c47af0d'
(
    release String COMMENT 'Dump file name, e.g. qmdb__v1_8__022026.sql.gz',
    size UInt64 COMMENT 'Compressed size of the dump, bytes',
    etag String COMMENT 'ETag of the dump on static.oqmd.org',
    modified DateTime COMMENT 'Last-Modified of the dump (UTC)',
    table String COMMENT 'The table loaded, e.g. oqmd_atoms',
    rows UInt64 COMMENT 'Rows read from the dump for that table (for oqmd: standard formation energies joined)',
    loaded_at DateTime COMMENT 'When it was loaded'
)
ENGINE = MergeTree
ORDER BY table
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
