-- Every peer of every torrent in every snapshot: one row per (torrent, peer_id) per half hour, with
-- how much the peer had left, had downloaded and uploaded in this session, and how long it had been
-- connected, as the tracker's statistics page showed it.
ATTACH TABLE datasets.bittorrent_alluvion_sessions UUID 'dabd7eef-0145-5b7d-a6f9-7166d8bf9afc'
(
    tracker LowCardinality(String) COMMENT 'alluvion or crapness',
    snapshot DateTime('UTC') COMMENT 'when the snapshot started, from its file name; the collector''s wall clock, stored as written',
    server_time DateTime('UTC') COMMENT 'the tracker''s clock when it served the torrent page, as written',
    info_hash String,
    torrent_size UInt64 COMMENT 'bytes, rounded as the page shows it',
    is_complete Bool COMMENT 'listed among the seeders (Completes) rather than the leechers',
    rank UInt32 COMMENT 'position in its list on the page',
    peer_id String COMMENT 'the 20-byte peer id the client chose, hex; the client and version are often readable in it',
    remaining UInt64 COMMENT 'bytes still to download; 0 for a seeder',
    downloaded UInt64 COMMENT 'bytes downloaded in this session, rounded as shown',
    uploaded UInt64 COMMENT 'bytes uploaded in this session, rounded as shown',
    connected Int32 COMMENT 'seconds since the session started; negative on 178 rows, where the tracker''s clock went back (26 October to 3 November 2003)',
    ipid Nullable(String) COMMENT 'the tracker''s hash of the peer''s IP address, from the peer''s own page, which was saved only in the on-the-hour snapshots; NULL in the half-hour ones and where the page was missing or broken'
)
ENGINE = MergeTree
ORDER BY (tracker, info_hash, peer_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
