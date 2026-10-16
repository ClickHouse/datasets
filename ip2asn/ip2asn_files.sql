-- The load ledger: one row per source snapshot.
ATTACH TABLE datasets.ip2asn_files UUID '9c8191dd-9d16-56e7-9fb1-853a6b1bc91a'
(
    source LowCardinality(String),              -- iptoasn, bgptools, dbip
    stem String,                                -- the snapshot: YYYY-MM-DD or YYYY-MM
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (source, stem)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
