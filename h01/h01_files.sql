-- The load ledger of h01_objects: one row per export file, written after its rows are in.
ATTACH TABLE datasets.h01_files UUID 'c597d46c-5bbb-57da-b4dd-31483a6f154a'
(
    path String,
    rows UInt64 COMMENT 'Lines in the file, counted separately from the insert',
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
