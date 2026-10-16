-- The load ledger: one row per source file.
ATTACH TABLE datasets.atlas_files UUID '6ad41fd7-fc4e-5b49-a571-5032623cd571'
(
    kind LowCardinality(String),                -- probes, measurements, anchors, connections
    stem String,                                -- YYYYMMDD, or YYYY-MM-DDTHHMM for connections
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, stem)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
