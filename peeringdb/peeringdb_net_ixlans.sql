-- Which networks are on which peering LAN, with the addresses they hold there and the port speed
-- they claim. This is the big one: it is the registered map of who could peer with whom, and
-- where.
--
-- Presence is not peering. Two networks on the same LAN are in a position to exchange traffic
-- directly; whether they do is not recorded anywhere public. What this table gives is the
-- denominator.
ATTACH TABLE datasets.peeringdb_net_ixlans UUID '69f27f41-183f-57e8-a293-9edab2a3723c'
(
    asn UInt32,
    ix_id UInt32,
    snapshot_date Date,
    id UInt32,
    net_id UInt32,
    ixlan_id UInt32,
    name String,                                -- the exchange's name, denormalised by PeeringDB
    ipaddr4 String,
    ipaddr6 String,
    speed UInt32,                               -- claimed port speed, Mbit/s
    is_rs_peer Bool,                            -- peers with the exchange's route server
    operational Bool,
    bfd_support Bool,
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (asn, ix_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
