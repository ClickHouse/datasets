-- Who was watching: every peer seen in two PPLive TV channels by crawlers on PlanetLab nodes over a
-- day in January 2007, one row per peer per crawl. Peer ids are SHA-1 hashes of the host id, from
-- the source.
ATTACH TABLE datasets.pplive_snapshots UUID '77072bad-1844-584e-b3dc-b646168ffa30'
(
    channel UInt8 COMMENT '1 or 2',
    hour UInt8 COMMENT 'China time (UTC+8); the source gives no date',
    minute UInt8,
    crawler LowCardinality(String) COMMENT 'the PlanetLab node that ran the crawl',
    peer String COMMENT 'SHA-1 of the peer''s host id, hex'
)
ENGINE = MergeTree
ORDER BY (channel, hour, minute, crawler, peer)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
