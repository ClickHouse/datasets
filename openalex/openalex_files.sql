-- The load ledger: one row per source file per target table.
--
-- A works file feeds four tables and is read four times, once per table, so the unit of work here
-- is (file, table) rather than file. That is also what makes the backfill resumable at the right
-- granularity: the abstracts pass is five times the bytes of the references pass, and losing one
-- should not mean redoing the other.
--
-- `source_rows` is the record count the snapshot's own manifest.json states for that file, so the
-- reconciliation has three counters and one of them is not ours: the manifest says how many
-- records the file holds, the ledger says how many rows we made from it, and the table says how
-- many are there. For openalex_works those three should be equal; for the exploded tables the
-- ledger is rows written and the manifest is works read, which is the ratio the monitor checks.
ATTACH TABLE datasets.openalex_files UUID '5d865ce6-da28-5b44-b1fa-7229fa00cb13'
(
    entity LowCardinality(String),              -- works, authors, sources, …
    target LowCardinality(String),              -- the table the rows went into
    file String,                                -- key under s3://openalex/data/parquet/
    updated_date Date,                          -- the snapshot partition the file sits in
    bytes UInt64,                               -- content_length from the manifest
    source_rows UInt64,                         -- record_count from the manifest
    rows_loaded UInt64,                         -- what the INSERT actually wrote
    snapshot_date Date,                         -- the release this file belongs to
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (entity, target, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
