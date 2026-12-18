-- The load ledger of relaion_5b: one row per Parquet file of the three pinned Hugging Face revisions,
-- written after the file's rows are in. sum(rows) here equals count() of relaion_5b; the monitor checks it.
ATTACH TABLE datasets.relaion_5b_files UUID '935849d4-de30-5bd9-ab7b-b83be8e0fa40'
(
    path String,                -- 'part-00000-339dc23d-0869-4dc0-9390-b4036fcc80c2-c000.snappy.parquet'
    revision String,            -- the Hugging Face commit the file was read at; one per subset
    rows UInt64,                -- rows in the file, from its Parquet metadata
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
