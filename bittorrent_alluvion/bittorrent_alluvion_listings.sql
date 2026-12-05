-- The torrent list of two BitTorrent trackers, alluvion.org and crapness.com, as UMass saved it every
-- 30 minutes from 23 October to 10 December 2003: one row per torrent per snapshot, with the seeders
-- (complete) and leechers (incomplete) the tracker counted at that moment.
ATTACH TABLE datasets.bittorrent_alluvion_listings UUID 'efcb0d9d-52db-5ce4-a27c-86d2c79cd95c'
(
    tracker LowCardinality(String) COMMENT 'alluvion or crapness',
    snapshot DateTime('UTC') COMMENT 'when the snapshot started, from its file name; the collector''s wall clock (US Eastern), stored as written',
    server_time DateTime('UTC') COMMENT 'the tracker''s own clock at the bottom of the page, as written; see README',
    info_hash String COMMENT 'hex SHA-1 of the torrent''s info dictionary',
    size UInt64 COMMENT 'bytes, from the page''s rounded figure (e.g. 653.55 MB)',
    uploaded DateTime('UTC') COMMENT 'when the torrent was registered, by the tracker''s clock',
    complete UInt32 COMMENT 'seeders',
    incomplete UInt32 COMMENT 'leechers'
)
ENGINE = MergeTree
ORDER BY (tracker, info_hash, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
