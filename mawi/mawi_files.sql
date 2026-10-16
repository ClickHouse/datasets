-- The load ledger: one row per samplepoint-month of trace pages.
ATTACH TABLE datasets.mawi_files UUID '199ef184-b2d4-5fc9-82f1-d843d8ed412d'
(
    samplepoint LowCardinality(String),
    month String,                               -- YYYYMM
    traces UInt32,                              -- analysis pages parsed
    rows_loaded UInt64,                         -- across all three tables
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (samplepoint, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
