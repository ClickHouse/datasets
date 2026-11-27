-- The load ledger: one row per Planetary Computer GeoParquet export file whose rows are in a scene
-- table. About 470 rows: one file per month per collection (a year per file for Landsat before
-- 2025, see the README).
--
-- Planetary Computer re-exports a month as a NEW file each time items are added to it, and the
-- file name carries the time of the newest item, so the newest file of a month is a superset of
-- every earlier one. When a newer file for a month is loaded, the rows of the older file are
-- deleted from the scene table and so is its row here - this table only ever lists files that are
-- in the table now, and the monitor checks that its row counts add up to the table's.
ATTACH TABLE datasets.satellite_scenes_files UUID '827536f0-e8dd-5516-8f89-7fd9deba0bd5'
(
    collection LowCardinality(String),          -- Planetary Computer collection id, e.g. 'sentinel-2-l2a'
    period_start String,                        -- the first timestamp in the file name: the month (or year) it covers
    file String,                                -- blob name in pcstacitems/items
    last_modified DateTime,                     -- the blob's Last-Modified: when Planetary Computer exported it
    file_rows UInt64,                           -- rows in the Parquet file, from its own metadata
    rows_loaded UInt64,                         -- rows the INSERT wrote, from query_log
    unknown_columns Array(String),              -- properties in the file this loader does not map; should be empty
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (collection, period_start, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
