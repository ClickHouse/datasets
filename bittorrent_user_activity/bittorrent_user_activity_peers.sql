-- 3,570,587 peers the crawler connected to. The IP address is cut to its first octet by the source;
-- the country and client signature are what the peer's address and handshake gave.
ATTACH TABLE datasets.bittorrent_user_activity_peers UUID '45993826-9cb2-542f-a851-42e8035ef25f'
(
    id UInt32 COMMENT 'bittorrent_user_activity_peer_snapshots.peer_id',
    ipaddress LowCardinality(String) COMMENT 'first octet only, as published: 67.XXX.XXX.XXX',
    useragent LowCardinality(String) COMMENT 'BitTorrent client and version, as the source wrote it (HTML entities kept: &#181;Torrent is µTorrent); empty on 3,552',
    country LowCardinality(String) COMMENT 'ISO 3166 code from the address; empty on 17,405',
    last_seen DateTime('UTC'),
    created DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
