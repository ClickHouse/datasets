-- The loader's ledger: one row per file read, with the row count it produced.
--
-- The rest of this dataset is a snapshot, replaced whole on each run. This accumulates, and it is
-- how to tell what the snapshot was made of - which 1,700 files, how big they were, and when BLS
-- last changed each one. The loader also uses it to decide what to download: a file whose size
-- and timestamp in the directory listing match the ledger is read from the local cache instead.
--
--     -- What BLS has revised most recently.
--     SELECT survey, file, modified, rows FROM datasets.bls_files FINAL ORDER BY modified DESC LIMIT 20
--
-- `rows` is the number of lines the file yielded before deduplication, so summing it over a
-- survey is larger than that survey's row count in bls_observations: the `.data.0.Current` files
-- repeat recent years that the subject files also hold. The gap between the two is exactly the
-- overlap, and the monitor checks it is nothing more than that.
ATTACH TABLE datasets.bls_files UUID '4026e5e9-39fe-5cf5-85bf-9011202dd725'
(
    survey LowCardinality(String),
    file String,                                -- 'cu.data.0.Current', as published
    -- 'data', 'series' or a dimension name - what the loader did with it. The documentation
    -- files (.txt, .contacts) are not loaded and are not listed.
    kind LowCardinality(String),
    bytes UInt64,
    -- When BLS last changed the file. The directory listing prints a naive local timestamp; it is
    -- US Eastern, which was settled by comparing one against the same file's Last-Modified header
    -- (11/10/2026 8:30 AM in the listing, Tue, 10 Nov 2026 13:30:00 GMT over HTTP). Stored in UTC.
    modified DateTime('UTC'),
    rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (survey, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
