-- The load ledger: one row per source file taken from Hugging Face.
--
-- `documents` is the number of JSONL records read and `pages` the number of page markers found
-- in them, so the monitor can reconcile the table against both. `empty_pages` is recorded
-- because it is a property of the corpus rather than a fault, and a release where it suddenly
-- changed would mean the OCR had been redone.
ATTACH TABLE datasets.epstein_files_sources UUID 'f9447e6a-5aa4-573e-b0bf-3feeb5204544'
(
    repo String,                                -- the Hugging Face dataset id
    revision String,                            -- the commit the file was taken from
    file String,
    bytes UInt64,
    documents UInt64,
    pages UInt64,
    rows_loaded UInt64,
    empty_pages UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. One row per source file.
ORDER BY (repo, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
