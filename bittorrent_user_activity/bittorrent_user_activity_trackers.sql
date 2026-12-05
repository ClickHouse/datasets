-- The 2,019 BitTorrent trackers the CMU / Brown crawler scraped in October - December 2008, as named
-- in the .torrent files it pulled from The Pirate Bay and Mininova RSS feeds.
ATTACH TABLE datasets.bittorrent_user_activity_trackers UUID '5d53dbeb-38ec-5027-b1ee-58c21258c665'
(
    id UInt32 COMMENT 'bittorrent_user_activity_torrent_snapshots.tracker_id',
    url String COMMENT 'announce URL',
    created DateTime('UTC') COMMENT 'when the crawler first saw the tracker; the source''s wall clock, time zone not stated'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
