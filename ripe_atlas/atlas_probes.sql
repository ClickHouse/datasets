-- Every RIPE Atlas probe, as the network saw it, one snapshot a day since March 2014.
--
-- Atlas is ~13,000 small hardware probes and software probes in people's homes and offices, which
-- together form the largest active measurement network on the internet. This table is the
-- *inventory*: where each probe is, which AS and prefix it sits in, when it last connected, and
-- how much of its life it has spent online.
--
-- That makes it the vantage-point table for every other measurement dataset here. It is also, on
-- its own, a decade-long record of churn in residential networks: probe 1 has been connected since
-- October 2010, and its prefix and ASN columns say what happened to the line it is on.
--
-- Coordinates are what the probe's host declared and what RIPE publishes - deliberately imprecise.
-- address_v4 and address_v6 are null for probes whose hosts did not make them public; 'is_public'
-- says which, and the null is a choice rather than a gap.
ATTACH TABLE datasets.atlas_probes UUID '754d72fb-6e77-543b-a7fc-2203e0be1995'
(
    id UInt32,
    snapshot_date Date,
    address_v4 Nullable(IPv4),                  -- null when the host did not publish it
    address_v6 Nullable(IPv6),
    asn_v4 Nullable(UInt32),
    asn_v6 Nullable(UInt32),
    prefix_v4 String,
    prefix_v6 String,
    country_code LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    is_anchor Bool,
    is_public Bool,
    status UInt8,                               -- 1 Connected, 2 Disconnected, 3 Abandoned, ...
    status_name LowCardinality(String),
    status_since Nullable(DateTime),
    first_connected Nullable(DateTime),
    total_uptime UInt64,                        -- seconds online over the probe's whole life
    tags Array(String)                          -- 'home', 'nat', 'system-ipv6-works', ...
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
