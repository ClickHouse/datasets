-- The loader's ledger: one row per source file, what it held and when it landed.
ATTACH TABLE datasets.dino10b_files UUID '9f18c9c3-536f-5348-a472-da06e46a99bc'
(
    file String,                            -- 'chunked_base_10B/chunk_0000.bvecs'
    target LowCardinality(String),          -- which table it went into
    first_id UInt64,                        -- the id the file's first vector was given
    vectors UInt64,
    bytes UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
