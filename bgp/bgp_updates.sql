-- Every BGP announcement and withdrawal the collectors recorded, at full fidelity.
--
-- This is the event stream behind datasets.bgp_ribs: not the state of the routing table but every
-- change to it, timestamped to the microsecond. One collector produces ~25 million rows a day.
--
-- 'kind' is 'A' for an announcement and 'W' for a withdrawal. A withdrawal carries nothing but the
-- prefix - no path, no next hop, no communities - because that is all the protocol sends, so those
-- columns are empty rather than null for W rows: the distinction between "withdrawn" and "path
-- unknown" is already in 'kind'.
--
-- Sorted by prefix first, for the same reason as bgp_ribs: "everything that happened to this
-- prefix" is the question, and a part is one collector's one day, so a time range still prunes to
-- the parts that can hold it.
ATTACH TABLE datasets.bgp_updates UUID 'b101943d-8c43-512b-bd4b-3b25bb42ace7'
(
    prefix_ip IPv6,
    prefix_length UInt8,
    ts DateTime64(6, 'UTC'),                    -- microseconds where the MRT record carries them
    collector LowCardinality(String),
    peer_asn UInt32,
    peer_ip IPv6,
    kind Enum8('A' = 1, 'W' = 2),               -- announcement or withdrawal
    as_path Array(UInt32),                      -- empty for W
    origin_asn UInt32,                          -- 0 for W
    origin_protocol LowCardinality(String),
    next_hop IPv6,
    local_pref UInt32,
    med UInt32,
    communities Array(String),
    atomic_aggregate Bool,
    aggregator String
)
ENGINE = MergeTree
ORDER BY (prefix_ip, prefix_length, ts, collector, peer_asn)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
