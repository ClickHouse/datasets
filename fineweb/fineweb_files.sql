-- The load ledger of fineweb: one row per Parquet file of the pinned Hugging Face revision, written
-- after the file's rows are in. sum(rows) here equals count() of fineweb; the monitor checks it.
ATTACH TABLE datasets.fineweb_files UUID 'f17f1a95-5a4a-5a98-b6ae-a22e9b67b92f'
(
    path String,                -- 'data/CC-MAIN-2013-20/000_00000.parquet'
    revision String,            -- the Hugging Face commit the file was read at
    rows UInt64,                -- rows in the file, from its Parquet metadata
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
