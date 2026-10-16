-- The global routing table, as each collector's peers gave it to them, one snapshot a day.
--
-- A row is one route: this peer, at this collector, on this day, had this path to this prefix.
-- A single snapshot of one collector is ~19 million rows, because the collector keeps what every
-- one of its ~50 peers said separately - that redundancy is the whole value, since disagreement
-- between peers is what makes a hijack, a leak or a partition visible at all.
--
-- The sort key leads with the prefix because the question this table exists for is "what was the
-- routing for this address, and when did it change". Time comes second: a part is one collector's
-- one day, so the part-level minimum and maximum of snapshot_time still prune a date range down to
-- the parts that can contain it, even though the primary key is not time-ordered.
--
-- as_path is left as the sequence it is. The origin is the last element and is also materialised
-- as origin_asn, because asking "who announced this" should not require an array subscript on
-- half a trillion rows. AS_SET segments - the '{65001,65002}' braces in the source - are flattened
-- into the path in the order bgpdump prints them, so an AS appearing twice is normal and
-- length(as_path) is a hop count only approximately.
ATTACH TABLE datasets.bgp_ribs UUID '57ac9cfd-6ac5-58a9-86e8-d78f15afd1b6'
(
    prefix_ip IPv6,                             -- IPv4 prefixes as ::ffff:a.b.c.d
    prefix_length UInt8,
    snapshot_time DateTime,                     -- the dump's own timestamp, UTC
    collector LowCardinality(String),           -- route-views2, rrc00, ...
    peer_asn UInt32,                            -- the AS that gave the collector this route
    peer_ip IPv6,
    as_path Array(UInt32),
    origin_asn UInt32,                          -- last element of as_path
    origin_protocol LowCardinality(String),     -- IGP, EGP, INCOMPLETE
    next_hop IPv6,
    local_pref UInt32,
    med UInt32,
    communities Array(String),                  -- '65000:100' and the large/extended forms
    atomic_aggregate Bool,
    aggregator String                           -- '<asn> <address>', '' when absent
)
ENGINE = MergeTree
ORDER BY (prefix_ip, prefix_length, snapshot_time, collector, peer_asn)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
