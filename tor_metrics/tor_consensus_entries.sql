-- Every relay in every hourly Tor network consensus since October 2007: one row per relay per
-- consensus, about 1.1 billion rows.
--
-- The consensus is the document the directory authorities vote on and sign each hour, and the one
-- every Tor client downloads to choose its paths: which relays exist, at what address, with which
-- flags (Guard, Exit, Stable, BadExit, ...), at what bandwidth weight. A relay absent from a
-- consensus was not usable by clients that hour.
--
--     SELECT toDate(valid_after) AS day, count() / 24 AS relays
--     FROM datasets.tor_consensus_entries GROUP BY day ORDER BY day
--
-- `fingerprint` is the hex SHA-1 of the relay's identity key and is stable for the life of the
-- relay; nicknames are not unique. `descriptor_digest` joins to tor_server_descriptors for the
-- relay's platform, contact and full exit policy.
--
-- Tor Project CollecTor (https://collector.torproject.org/archive/relay-descriptors/consensuses/),
-- CC0 1.0 (https://metrics.torproject.org/: "Data on this site is freely available under a CC0 no
-- copyright declaration").
ATTACH TABLE datasets.tor_consensus_entries UUID '2a3cc214-3343-506c-8c15-21a7fea16e1b'
(
    fingerprint String COMMENT 'Relay identity: SHA-1 of its identity key, 40 upper-case hex digits',
    valid_after DateTime COMMENT 'The consensus this row is from (hourly), UTC',
    nickname String COMMENT 'Self-chosen name; not unique',
    descriptor_digest String COMMENT 'SHA-1 of the server descriptor the authorities used, hex; joins tor_server_descriptors',
    published DateTime COMMENT 'When that server descriptor was published, UTC',
    address IPv4 COMMENT 'IPv4 address of the OR port',
    or_port UInt16,
    dir_port UInt16 COMMENT '0 if none',
    or_addresses Array(String) COMMENT 'Further OR addresses (the "a" lines), in practice IPv6 as [addr]:port; absent from early consensuses',
    flags Array(LowCardinality(String)) COMMENT 'Flags the authorities assigned: Running, Valid, Fast, Stable, Guard, Exit, BadExit, HSDir, V2Dir, Authority, ...',
    version LowCardinality(String) COMMENT 'The "v" line, e.g. Tor 0.4.9.15; empty if absent',
    protocols LowCardinality(String) COMMENT 'Supported subprotocol versions (the "pr" line, since 2016)',
    bandwidth Nullable(UInt32) COMMENT 'Consensus weight (the "w" line Bandwidth=), in kilobytes per second units; NULL in early consensuses without "w" lines',
    unmeasured Bool COMMENT 'The weight came from the relay''s own claim, not bandwidth authority measurement',
    exit_policy_summary LowCardinality(String) COMMENT 'The "p" line: accept or reject plus a port list, e.g. reject 1-65535 for a non-exit'
)
ENGINE = MergeTree
ORDER BY (fingerprint, valid_after)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
