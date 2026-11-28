-- The load ledger for the four small tables, one row per endpoint, replaced on every load.
--
-- These endpoints, unlike plays, do report a `count`, and `source_count` is that figure as the
-- first page gave it. Each table is rebuilt whole in a staging table and swapped in only when the
-- rows staged are at least the API's count and the insert wrote exactly what was read, so
-- `rows_loaded` is what the table holds; the monitor reconciles the two.
ATTACH TABLE datasets.kexp_lists UUID 'b6104141-b598-5517-b877-1b32b5d305bc'
(
    endpoint LowCardinality(String) COMMENT 'shows, hosts, programs or timeslots',
    source_count UInt32 COMMENT 'the API''s count, from the first page',
    rows_loaded UInt32,
    requests UInt32,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY endpoint
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
