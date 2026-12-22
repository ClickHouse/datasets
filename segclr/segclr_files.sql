-- The load ledger: one row per unit of consecutive ZIP shards, written after its rows are in.
ATTACH TABLE datasets.segclr_files UUID 'abf5d547-fb85-5644-aebc-60c575ca15de'
(
    table LowCardinality(String),
    first_shard UInt32,
    shards UInt32,
    bytes UInt64 COMMENT 'Size of the ZIP files',
    segments UInt64 COMMENT 'CSV members in the archives, one per segment, counted from their directories',
    rows UInt64,
    loaded_at DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (table, first_shard)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
