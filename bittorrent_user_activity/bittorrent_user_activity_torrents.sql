-- 56,075 torrents posted to The Pirate Bay and Mininova between 28 October and 9 December 2008,
-- picked up from the sites' RSS feeds by the CMU / Brown instrumented-client crawler. 14,885 of
-- them have tracker snapshots; most of the rest were rejected as Invalid before the first check.
ATTACH TABLE datasets.bittorrent_user_activity_torrents UUID '948907bf-19cf-5f77-877f-9d922584dff4'
(
    id UInt32,
    source LowCardinality(String) COMMENT 'The Pirate Bay or Mininova',
    category LowCardinality(String) COMMENT 'the site''s RSS feed the torrent came from',
    first_checked Nullable(DateTime('UTC')) COMMENT 'NULL: never checked',
    last_checked Nullable(DateTime('UTC')),
    last_peer Nullable(DateTime('UTC')) COMMENT 'the last time a peer was seen',
    last_tracker Nullable(DateTime('UTC')) COMMENT 'the last time a tracker answered',
    status LowCardinality(String) COMMENT 'Active, Dead (no peers for six hours), Ignore or Invalid',
    info_url String COMMENT 'the torrent''s page on the site (both sites are gone)',
    torrent_url String,
    info_hash String COMMENT 'hex SHA-1; empty on one row (id 550)',
    name String,
    created DateTime('UTC'),
    updated DateTime('UTC'),
    closed Nullable(DateTime('UTC')) COMMENT 'when the crawler stopped following it'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
