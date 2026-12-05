-- Who was talking to whom: the partner (neighbour) list a PPLive peer returned each time a crawler
-- probed it, January 2007. One row per answered probe; peers that never answered (behind NAT or
-- firewall) have no rows.
ATTACH TABLE datasets.pplive_partners UUID '20706106-ffd5-5bda-b601-b50432c4ef8d'
(
    channel UInt8 COMMENT '1 or 2',
    hour UInt8 COMMENT 'China time (UTC+8) of the crawl; the source gives no date',
    minute UInt8,
    crawler LowCardinality(String) COMMENT 'the PlanetLab node that probed',
    peer String COMMENT 'the probed peer: SHA-1 of its host id, hex',
    response UInt16 COMMENT 'the probe number (the source: "number of probes we make for the current peer")',
    second UInt32 COMMENT 'the source''s second= field, which its README calls "time at which we crawl"; as written',
    microsecond UInt32 COMMENT 'the source''s microsecond= field, as written; it is not bounded by 999,999',
    partners Array(String) COMMENT 'the peer''s partners at that moment, as hashed peer ids'
)
ENGINE = MergeTree
ORDER BY (channel, hour, minute, peer, response)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
