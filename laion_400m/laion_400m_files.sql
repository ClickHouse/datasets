-- The load ledger of laion_400m: one row per file of the original release, written after its rows are
-- in. sum(kept) here equals count() of laion_400m; the monitor checks it.
ATTACH TABLE datasets.laion_400m_files UUID '0d69fb08-f5b0-50a0-9368-b24cbe3442d6'
(
    file UInt16,                -- 0-409: metadata_<file>.parquet, img_emb_<file>.npy, text_emb_<file>.npy
    rows UInt64,                -- rows in the original file
    kept UInt64,                -- of those, rows the cleaned release has, now in laion_400m
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
