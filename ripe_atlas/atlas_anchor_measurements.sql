-- The anchoring mesh: which measurement targets which anchor, every day. Each row ties a
-- measurement id to the anchor it points at, so a result fetched from the API can be placed on the
-- map without a second lookup.
ATTACH TABLE datasets.atlas_anchor_measurements UUID 'db9d24f1-4fee-5a9d-a030-775c11faeee9'
(
    msm_id UInt64,
    probe_id UInt32,                            -- the anchor this measurement targets
    snapshot_date Date,
    type LowCardinality(String),                -- ping, traceroute, dns, ...
    msm_status LowCardinality(String),
    fqdn String,
    country LowCardinality(String),
    latitude Nullable(Float64),                 -- degrees; the source is radians
    longitude Nullable(Float64),
    asn_v4 Nullable(UInt32),
    asn_v6 Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (msm_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
