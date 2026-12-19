-- The load ledger of laion_natural: one row per Parquet file of the pinned Hugging Face revision, written
-- after the file's rows are in. sum(rows) here equals count() of laion_natural; the monitor checks it.
ATTACH TABLE datasets.laion_natural_files UUID '86624518-38a5-549c-ae7e-6291a6146509'
(
    path String,                -- 'data/relaion2b_features_00000.parquet'
    revision String,            -- the Hugging Face commit the file was read at
    rows UInt64,                -- rows in the file, from its Parquet metadata
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
