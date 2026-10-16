-- Which ASes are present at which exchange, with the addresses they hold on its peering LAN.
-- Presence is not peering: being at the same exchange means two networks *could* peer directly,
-- which is what makes this the denominator for any question about whether they do.
ATTACH TABLE datasets.caida_ixp_members UUID 'f8b63a51-eb65-555b-80f6-c4fb5410e51d'
(
    asn UInt32,
    ix_id UInt32,
    snapshot Date,
    ipv4 Array(String),                         -- the AS's addresses on this exchange's LAN
    ipv6 Array(String)
)
ENGINE = MergeTree
ORDER BY (asn, ix_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
