-- 123,916,260 readings of one peer's state in one torrent snapshot: transfer rates, totals and how
-- much of the content it had. The crawler reconnected to each peer repeatedly while the torrent was
-- alive. Speeds are bytes per second, totals bytes, as libtorrent reported them.
ATTACH TABLE datasets.bittorrent_user_activity_peer_snapshots UUID '94db55fe-a64d-5073-96fb-5af0dcb4ac8d'
(
    id UInt32,
    peer_id UInt32,
    torrent_snapshot_id UInt32,
    upload_speed Float32,
    download_speed Float32,
    payload_upload_speed Float32,
    payload_download_speed Float32,
    total_upload UInt64 COMMENT 'bytes the crawler sent to this peer',
    total_download UInt64 COMMENT 'bytes the crawler received from this peer',
    fail_count UInt16,
    hashfail_count UInt16,
    progress Float64 COMMENT 'fraction of the content the peer had, 0..1',
    created DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY (torrent_snapshot_id, peer_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
