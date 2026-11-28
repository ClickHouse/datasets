-- One row per hourly Tor network consensus since October 2007: the header of the document whose
-- relay lines are tor_consensus_entries.
--
-- `relays` is counted from the consensus text itself (its "r" lines), so it doubles as the check
-- on the entries table: sum(relays) for a month equals the entries for that month.
--
--     SELECT valid_after, params['cc_alg'], bandwidth_weights['Wgg']
--     FROM datasets.tor_consensuses ORDER BY valid_after DESC LIMIT 24
--
-- Tor Project CollecTor (https://collector.torproject.org/archive/relay-descriptors/consensuses/),
-- CC0 1.0 (https://metrics.torproject.org/: "Data on this site is freely available under a CC0 no
-- copyright declaration").
ATTACH TABLE datasets.tor_consensuses UUID '2437496f-fc29-5ff2-aef4-b6ab8c821c68'
(
    valid_after DateTime COMMENT 'Start of the hour the consensus is for, UTC',
    fresh_until DateTime,
    valid_until DateTime,
    consensus_method UInt16 COMMENT 'Version of the algorithm the authorities used to compute it',
    known_flags Array(String),
    client_versions Array(String) COMMENT 'Tor versions recommended for clients',
    server_versions Array(String) COMMENT 'Tor versions recommended for relays',
    params Map(String, Int64) COMMENT 'Network-wide parameters (the "params" line), e.g. cc_alg, DoS limits',
    bandwidth_weights Map(String, Int64) COMMENT 'Path-selection weights Wgg, Wee, ... in units of 1/10000; empty in early consensuses',
    recommended_client_protocols String,
    recommended_relay_protocols String,
    required_client_protocols String,
    required_relay_protocols String,
    shared_rand_current String COMMENT 'The shared random value (since 2016), base64',
    authorities Array(String) COMMENT 'Nicknames of the directory authorities whose votes were combined',
    signatures UInt8 COMMENT 'Directory signatures on the document',
    relays UInt32 COMMENT 'Relays listed ("r" lines)',
    relays_with_bandwidth UInt32 COMMENT 'Relays with a "w" bandwidth line',
    bytes UInt32 COMMENT 'Size of the consensus document',
    file String COMMENT 'Path inside the archive',
    archive LowCardinality(String) COMMENT 'CollecTor monthly archive the consensus came from'
)
ENGINE = MergeTree
ORDER BY valid_after
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
