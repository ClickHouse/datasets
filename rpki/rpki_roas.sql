-- Every RPKI Route Origin Authorisation, every day since 2015: which AS is cryptographically
-- authorised to originate which prefix, as the global repository actually resolved on that day.
--
-- A ROA is the signed statement "AS X may announce prefix P, at lengths up to M". It is what turns
-- a BGP announcement from a claim into a checkable claim, and the whole point of keeping the daily
-- history is that validity is a function of time: an announcement that is RPKI-valid today may
-- have been invalid, or unsigned, when it was made.
--
-- The rows are what RIPE NCC's validator saw in the repository that day, not what any one registry
-- issued - so a ROA appears under the TAL whose trust anchor leads to it, and a prefix can be
-- covered by several ROAs at once, from different ASes and with different max lengths. Counting
-- distinct prefixes and counting rows are different questions.
--
-- max_length is the trap. A ROA for 10.0.0.0/16 with max_length 24 authorises every more-specific
-- announcement down to /24; the same ROA with max_length 16 authorises only the /16 exactly, and
-- makes every more specific announcement of that space *invalid* rather than merely unsigned. A
-- query that ignores max_length will call perfectly valid announcements invalid.
--
-- The sort key leads with the prefix so that "what covered this address, and when" is a range
-- scan, which is the question this table exists to answer.
ATTACH TABLE datasets.rpki_roas UUID 'cab947c4-0b91-52ed-97ad-a0f29dba86dc'
(
    prefix_ip IPv6,                             -- first address of the prefix; IPv4 as ::ffff:a.b.c.d
    prefix_length UInt8,                        -- as written in the prefix, in its own family
    asn UInt32,                                 -- the authorised origin AS; 0 means "nobody" (AS0 ROA)
    snapshot_date Date,                         -- the day's repository dump this row came from
    tal LowCardinality(String),                 -- trust anchor: ripencc, arin, apnic, lacnic, afrinic, ...
    max_length UInt8,                           -- longest prefix this ROA authorises
    prefix String,                              -- the prefix exactly as published
    not_before Nullable(DateTime),              -- validity of the certificate the ROA sits under
    not_after Nullable(DateTime),
    uri String                                  -- rsync URI of the .roa object
)
ENGINE = MergeTree
ORDER BY (prefix_ip, prefix_length, asn, snapshot_date, tal)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
