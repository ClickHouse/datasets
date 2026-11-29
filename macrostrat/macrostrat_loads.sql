-- The load ledger: one row per table per distinct content loaded.
--
-- Every macrostrat_ table is replaced whole from what the API returned, and the row here records
-- the SHA-256 of that content as extracted (the JSONEachRow the loader built), how many records it
-- held and how many rows the insert wrote; the loader refuses a swap where the two differ. An
-- update whose content hashes the same as the last load skips the table, so most weeks cost
-- requests and no writes.
--
-- For macrostrat_map_polygons the sha256 column holds the harvest's name instead (the month and
-- map_id range walked: '2026-12-0-0' is a full walk started in December 2026), because the
-- harvest is thousands of files rather than one.
ATTACH TABLE datasets.macrostrat_loads UUID 'e92a4c0f-9f15-5660-8edf-e0db5ba6330f'
(
    table_name LowCardinality(String),
    sha256 String COMMENT 'Hash of the extracted content; for the map polygons, the harvest''s name',
    records UInt64 COMMENT 'Records the API returned (for the polygons: polygons harvested)',
    rows_loaded UInt64 COMMENT 'Rows the insert wrote, from query_log; equal to records or the load was refused',
    bytes UInt64 COMMENT 'Size of the extracted content on disk',
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, sha256)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
