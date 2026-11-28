-- The loader's ledger: one row per table per export applied, written after the swap.
--
-- Every other vndb_ table is the state of VNDB on one morning, replaced whole by the next
-- export. A table whose converted content is byte-identical to what was loaded last time is not
-- swapped again (swapped = false) - most of the small reference tables do not change from one day
-- to the next, and a swap costs object operations on R2 - but it still gets its row, so that
-- "every table is at the latest export" is one query.
ATTACH TABLE datasets.vndb_snapshot UUID '2afdf46f-16de-54c3-9830-81ffdfd59819'
(
    dump DateTime('UTC') COMMENT 'The export''s TIMESTAMP file: when VNDB made it',
    table String,
    rows UInt64,
    sha1 String COMMENT 'Of the converted TSV, which is what decides whether a table needs swapping',
    swapped Bool,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dump, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
