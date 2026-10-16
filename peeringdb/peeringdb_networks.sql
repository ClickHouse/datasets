-- Every network registered in PeeringDB, daily since 2016.
--
-- PeeringDB is the address book networks keep for each other: if you want to peer with someone you
-- look them up here, and what you find is their AS number, their peering policy, how much traffic
-- they carry, and where they are physically present. It is self-reported, which is the point - it
-- is a statement of intent to peer, not a measurement - and it is the dataset the interconnection
-- economy actually runs on.
--
-- info_prefixes4 and info_prefixes6 are the network's own declared maximum prefix counts, used by
-- its peers to configure max-prefix limits. They are what the operator *says*, and comparing them
-- to what the network actually announces in datasets.bgp_ribs is a question worth asking.
ATTACH TABLE datasets.peeringdb_networks UUID '0eda2f0d-db29-5e12-b8dc-7ab2b1e5a4a8'
(
    asn UInt32,
    snapshot_date Date,
    id UInt32,                                  -- PeeringDB's own network id
    org_id UInt32,
    name String,
    name_long String,
    aka String,
    website String,
    irr_as_set String,                          -- the IRR object listing what this network routes
    looking_glass String,
    route_server String,
    info_type LowCardinality(String),           -- NSP, Content, Cable/DSL/ISP, Enterprise, ...
    info_types Array(String),
    info_scope LowCardinality(String),          -- Regional, Global, Europe, ...
    info_traffic LowCardinality(String),        -- a declared band, e.g. '100-200 Gbps'
    info_ratio LowCardinality(String),          -- Balanced, Heavy Outbound, ...
    info_prefixes4 UInt32,                      -- the network's declared max-prefix limits
    info_prefixes6 UInt32,
    info_unicast Bool,
    info_multicast Bool,
    info_ipv6 Bool,
    info_never_via_route_servers Bool,
    policy_general LowCardinality(String),      -- Open, Selective, Restrictive, No
    policy_locations LowCardinality(String),
    policy_ratio Bool,
    policy_contracts LowCardinality(String),
    policy_url String,
    fac_count UInt32,                           -- facilities and exchanges the network claims
    ix_count UInt32,
    rir_status LowCardinality(String),
    status LowCardinality(String),              -- 'ok' or 'pending'/'deleted' in older dumps
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (asn, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
