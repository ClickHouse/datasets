-- The organisation side of CAIDA's AS-to-organisation mapping: one row per organisation per
-- monthly snapshot. The same file carries both halves; this is the first section of it.
ATTACH TABLE datasets.caida_organizations UUID '57051902-cc3c-5c84-a8af-d54747f03061'
(
    org_id String,
    snapshot_date Date,
    org_name String,
    country LowCardinality(String),
    changed Nullable(Date),
    source LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (org_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
