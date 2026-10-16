-- The address ranges each peering LAN uses. Useful in reverse: an address seen in a traceroute
-- that falls inside one of these is a router interface *at* that exchange, which is how traceroute
-- paths get located at IXPs.
ATTACH TABLE datasets.peeringdb_ix_prefixes UUID '5b646879-8ba1-538b-975b-cda92daa9982'
(
    id UInt32,
    snapshot_date Date,
    ixlan_id UInt32,
    prefix String,
    prefix_ip IPv6,                             -- IPv4 as ::ffff:a.b.c.d
    prefix_length UInt8,
    protocol LowCardinality(String),            -- IPv4 or IPv6
    in_dfz Bool,                                -- whether the LAN prefix is globally routed
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (prefix_ip, prefix_length, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
