-- TorDNSEL exit lists since February 2010: which IP addresses traffic from each Tor exit relay
-- was actually seen leaving from. The Tor Project builds them by making connections through every
-- exit and noting the source address that arrives, which is often not the address the relay
-- advertises. These are the lists services use to tell whether a connection came through Tor.
--
-- One row per exit address per hourly list. The lists are full snapshots, so an address seen once
-- appears in every list for as long as the measurement is current; `exit_address_time` is when it
-- was measured.
--
--     SELECT exit_address, min(exit_address_time), max(exit_address_time)
--     FROM datasets.tor_exit_lists WHERE fingerprint = '...' GROUP BY exit_address
--
-- Tor Project CollecTor (https://collector.torproject.org/archive/exit-lists/), CC0 1.0
-- (https://metrics.torproject.org/: "Data on this site is freely available under a CC0 no
-- copyright declaration").
ATTACH TABLE datasets.tor_exit_lists UUID 'c15e4f0d-8443-5af9-ac71-b509d59e64f8'
(
    fingerprint String COMMENT 'Exit relay identity, 40 upper-case hex digits; joins tor_consensus_entries',
    list_time DateTime COMMENT 'When the list was generated (from its file name), UTC',
    exit_address IPv4 COMMENT 'Address the exit''s traffic was observed coming from',
    exit_address_time DateTime COMMENT 'When that observation was made, UTC',
    published DateTime COMMENT 'Publication time of the relay descriptor the list used, UTC',
    last_status Nullable(DateTime) COMMENT 'When the relay was last seen in a network status, UTC',
    downloaded Nullable(DateTime) COMMENT 'The list''s own "Downloaded" header; the format dropped it in 2016',
    archive LowCardinality(String) COMMENT 'CollecTor monthly archive the row came from'
)
ENGINE = MergeTree
ORDER BY (fingerprint, list_time, exit_address)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
