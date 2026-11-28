-- Every server descriptor a Tor relay published since December 2005: what the relay says about
-- itself - platform and operating system, operator contact, declared family, bandwidth, uptime and
-- full exit policy. Relays republish every 18 hours or on change, so a relay has many rows.
--
--     SELECT os, count() FROM datasets.tor_server_descriptors
--     WHERE published >= '2026-10-01' GROUP BY os ORDER BY 2 DESC
--
-- `descriptor_digest` is the SHA-1 of the descriptor (from "router" through "router-signature"),
-- computed at load, and is what tor_consensus_entries.descriptor_digest refers to. Keys and
-- signatures are not kept.
--
-- Tor Project CollecTor (https://collector.torproject.org/archive/relay-descriptors/server-descriptors/),
-- CC0 1.0 (https://metrics.torproject.org/: "Data on this site is freely available under a CC0 no
-- copyright declaration").
ATTACH TABLE datasets.tor_server_descriptors UUID 'fea4f31b-b47d-520e-8320-d9f16acc87de'
(
    fingerprint String COMMENT 'SHA-1 of the relay''s identity (signing) key, 40 upper-case hex digits',
    published DateTime COMMENT 'When the relay published the descriptor, UTC',
    descriptor_digest String COMMENT 'SHA-1 of the descriptor, upper-case hex; unique',
    nickname String,
    address IPv4,
    or_port UInt16,
    dir_port UInt16,
    platform LowCardinality(String) COMMENT 'e.g. Tor 0.4.9.11 on Linux',
    tor_version LowCardinality(String) COMMENT 'Parsed from platform',
    os LowCardinality(String) COMMENT 'Parsed from platform: the text after " on "',
    protocols LowCardinality(String) COMMENT 'The "proto" line (since 2016), or the older "protocols" line',
    uptime Nullable(UInt64) COMMENT 'Seconds the tor process had been running; NULL if absent or unparseable',
    bandwidth_rate UInt64 COMMENT 'Configured average bandwidth, bytes per second',
    bandwidth_burst UInt64 COMMENT 'Configured burst, bytes per second',
    bandwidth_observed UInt64 COMMENT 'Highest bandwidth the relay observed itself sustaining, bytes per second',
    extra_info_digest String COMMENT 'SHA-1 of the matching extra-info descriptor, hex; empty if none',
    family Array(String) COMMENT 'Relays the operator declares as run together ($fingerprint or nickname)',
    contact String COMMENT 'Operator contact as written; often obfuscated, may be any bytes',
    exit_policy Array(String) COMMENT 'The accept/reject lines in order; the first match wins',
    ipv6_policy LowCardinality(String) COMMENT 'IPv6 exit policy summary, e.g. accept 80,443',
    or_addresses Array(String) COMMENT 'Further OR addresses, e.g. [2001:db8::1]:9001',
    master_key_ed25519 String COMMENT 'Ed25519 master identity key (since 2015), base64',
    hidden_service_dir Bool,
    tunnelled_dir_server Bool,
    caches_extra_info Bool,
    allow_single_hop_exits Bool,
    hibernating Bool,
    overload_general Nullable(DateTime) COMMENT 'When the relay last reported being overloaded (since 2021)',
    bytes UInt32 COMMENT 'Size of the descriptor text',
    file String COMMENT 'File name inside the archive: the SHA-1 digest until about 2019, the SHA-256 of the file since',
    archive LowCardinality(String) COMMENT 'CollecTor monthly archive the descriptor was first loaded from'
)
ENGINE = MergeTree
ORDER BY (fingerprint, published)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
