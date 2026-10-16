-- The peering LANs of each exchange. Most exchanges have exactly one, which is why ixlan_id and
-- ix_id look interchangeable and are not: a network's presence is recorded against the LAN.
ATTACH TABLE datasets.peeringdb_ixlans UUID 'f3b0bb98-8fc5-5a12-b5c1-7c6158f9d326'
(
    id UInt32,
    snapshot_date Date,
    ix_id UInt32,
    name String,
    descr String,
    mtu UInt32,
    dot1q_support Bool,
    rs_asn UInt32,                              -- the route server's AS, 0 where there is none
    ixf_ixp_import_enabled Bool,
    ixf_ixp_member_list_url String,
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
