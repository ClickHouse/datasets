-- One swarm watched for 25 hours (9-10 May 2016): every answer to an announce request sent once a
-- second to each of the torrent's four working trackers and to the Mainline DHT through
-- router.bittorrent.com. 450,067 replies; the peers in them are anonymised by the source.
ATTACH TABLE datasets.bittorrent_peer_collector_replies UUID '8a3e5235-9859-5b69-8ba6-b1f15f2b1456'
(
    source LowCardinality(String) COMMENT 'tracker host, or router.bittorrent.com for the DHT',
    is_dht Bool COMMENT 'a DHT get_peers lookup rather than a tracker announce',
    time DateTime64(3, 'UTC') COMMENT 'when the reply arrived',
    request UInt32 COMMENT 'the collector''s request number: odd for trackers, even for the DHT',
    seeders Nullable(UInt32) COMMENT 'tracker replies only',
    leechers Nullable(UInt32) COMMENT 'tracker replies only',
    total Nullable(UInt32) COMMENT 'tracker replies only',
    peers Array(Int64) COMMENT 'the peers returned, each address replaced by the source with a fixed 64-bit token: the same address is the same token in every reply and source'
)
ENGINE = MergeTree
ORDER BY (source, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
