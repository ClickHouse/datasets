-- The load ledger: one row per published object, which is one scope and one year.
ATTACH TABLE datasets.mlab_files UUID '04717a41-f5a8-5097-8079-da86b28f0492'
(
    key String,                                 -- the object path in M-Lab's bucket
    scope LowCardinality(String),
    scope_id LowCardinality(String),
    year UInt16,
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY key
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
