-- Carriers: the companies that sell the transport between facilities, as distinct from the
-- networks that peer at them. A recent addition to PeeringDB.
ATTACH TABLE datasets.peeringdb_carriers UUID 'fbf15a5f-4b47-5368-bcb7-b6192b7c0e30'
(
    id UInt32,
    snapshot_date Date,
    org_id UInt32,
    name String,
    name_long String,
    aka String,
    website String,
    fac_count UInt32,
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
