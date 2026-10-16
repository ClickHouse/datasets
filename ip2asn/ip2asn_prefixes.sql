-- bgp.tools' view of the global table: every prefix, its origin AS, and how many of bgp.tools'
-- vantage points saw it. One snapshot a day.
--
-- 'hits' is the part that is not available anywhere else here - a prefix seen by three vantage
-- points and one seen by three thousand are very different claims, and it is the cheapest
-- available proxy for how widely a route actually propagated.
--
-- bgp.tools requires a descriptive User-Agent and rejects the default one with 403. The loader
-- sends this repository's URL, which is what they ask for.
ATTACH TABLE datasets.ip2asn_prefixes UUID '5a536b84-bf4c-5018-843f-096fc3960365'
(
    prefix_ip IPv6,
    prefix_length UInt8,
    snapshot_date Date,
    asn UInt32,
    hits UInt32                                 -- vantage points that saw this prefix
)
ENGINE = MergeTree
ORDER BY (prefix_ip, prefix_length, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
