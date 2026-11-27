-- Which Open Targets Platform release each ot_* table holds: one row per (release, dataset), with
-- the row count of its Parquet files. Not generated; gen-schema.sh leaves it alone.
ATTACH TABLE datasets.ot_releases UUID 'a5667f4e-5d86-5a2c-8f1c-822ae2288b62'
(
    release String,
    dataset String,
    source_rows UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (release, dataset)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
