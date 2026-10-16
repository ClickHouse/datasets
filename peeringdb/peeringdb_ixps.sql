-- Internet exchange points as their operators describe them. net_count is how many networks are
-- registered as present; ixf_net_count is how many the exchange's own IX-F member export reports,
-- and the two disagreeing is itself informative - one is self-reported by members, the other by
-- the exchange.
ATTACH TABLE datasets.peeringdb_ixps UUID 'fcc2dd5f-1782-58b3-8495-c1fe34906c06'
(
    id UInt32,
    snapshot_date Date,
    org_id UInt32,
    name String,
    name_long String,
    aka String,
    website String,
    city String,
    country LowCardinality(String),
    region_continent LowCardinality(String),
    media LowCardinality(String),               -- Ethernet, ATM, Mixed
    service_level LowCardinality(String),
    terms LowCardinality(String),
    proto_unicast Bool,
    proto_multicast Bool,
    proto_ipv6 Bool,
    net_count UInt32,
    fac_count UInt32,
    ixf_net_count UInt32,                       -- from the exchange's own IX-F member export
    ixf_last_import Nullable(DateTime),
    url_stats String,
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
