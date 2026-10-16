-- RIPE Atlas anchors: the few hundred well-connected, always-on probes hosted in datacentres that
-- also act as *targets*, so that the anchor-to-anchor mesh gives a dense, continuous picture of
-- the paths between networks.
--
-- Published as Parquet, one file a day, from 2025 onward - which is as far back as RIPE's archive
-- of this goes.
--
-- The source stores coordinates in *radians*. They are converted to degrees here, because a
-- latitude of 0.4368 is Dubai and nothing else in this collection would read it that way.
ATTACH TABLE datasets.atlas_anchors UUID 'aa445765-b609-52a7-be3c-027f5e0186a4'
(
    probe_id UInt32,                            -- joins to atlas_probes.id
    snapshot_date Date,
    fqdn String,
    country LowCardinality(String),
    latitude Nullable(Float64),                 -- degrees; the source is radians
    longitude Nullable(Float64),
    asn_v4 Nullable(UInt32),
    asn_v6 Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY (probe_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
