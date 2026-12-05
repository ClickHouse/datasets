-- 14,557,461 tracker scrapes: every three minutes the crawler asked each tracker of a followed
-- torrent how many peers it had, and recorded its own libtorrent client's view of the swarm.
ATTACH TABLE datasets.bittorrent_user_activity_torrent_snapshots UUID '35d04760-2e05-5680-ab8e-bb48c7e4d840'
(
    id UInt32 COMMENT 'bittorrent_user_activity_peer_snapshots.torrent_snapshot_id',
    torrent_id UInt32,
    tracker_id UInt32,
    status LowCardinality(String) COMMENT 'the crawler''s client state: Downloading, Seeding, Finished, ...',
    num_peers UInt32 COMMENT 'peers the client was connected to',
    num_complete Nullable(UInt32) COMMENT 'seeders the tracker reported; NULL on 28,179 scrapes it did not',
    num_incomplete Nullable(UInt32) COMMENT 'leechers the tracker reported; NULL on 24,314',
    num_seeds UInt32 COMMENT 'connected peers that were seeds',
    num_uploads UInt32,
    num_connections UInt32,
    distributed_copies Float32 COMMENT 'copies of the content the connected swarm holds between them',
    created DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (torrent_id, created)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
