-- The load ledger: one row per chunk of the source file, chunk = 1, 2, ... in file order, each of
-- MERKLEMAP_CHUNK_LINES lines except the last. Written after the chunk is staged and verified and
-- before it is moved into merklemap_dns; the chunk's staging table is dropped only after the move,
-- so "in the ledger and no staging table" is done, "in the ledger with a staging table" is a move
-- to finish, and "not in the ledger" is a chunk to load from scratch.
ATTACH TABLE datasets.merklemap_loads UUID '6b1af675-7fd4-555b-948a-0277fd38eabe'
(
    chunk UInt32,
    lines UInt64 COMMENT 'Hostnames (JSON lines) in the chunk',
    results UInt64 COMMENT 'Entries in their results arrays, counted from the source independently of the insert',
    empty_hosts UInt64 COMMENT 'Hostnames with an empty results array, which have no row in merklemap_dns',
    rows UInt64 COMMENT 'Rows staged for the chunk; equals results',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY chunk
SETTINGS disk = 'datasets', refresh_parts_interval = 43200
COMMENT 'Load ledger of merklemap_dns';
