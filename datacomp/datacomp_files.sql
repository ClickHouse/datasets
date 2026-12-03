-- The load ledger of datacomp: one row per Parquet file of the pinned Hugging Face revision, written
-- after the file's rows are in. sum(rows) here equals count() of datacomp; the monitor checks it.
ATTACH TABLE datasets.datacomp_files UUID '2f260a90-62bf-5e81-8d5c-4521973aa793'
(
    path String,                -- 'part_0/000229558fb8787ec73b7658d3874f4a.parquet'
    revision String,            -- the Hugging Face commit the file was read at
    rows UInt64,                -- rows in the file, from its Parquet metadata
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
