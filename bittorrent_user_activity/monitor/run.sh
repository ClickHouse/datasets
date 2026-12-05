#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen 2008 trace (byte sizes checked at download), so every count is exact.
t() { echo "\`$DB\`.bittorrent_user_activity_$1"; }
assert_query "trackers: 2,019 rows" "SELECT count() = 2019 FROM $(t trackers)"
assert_query "torrents: 56,075 rows" "SELECT count() = 56075 FROM $(t torrents)"
assert_query "peers: 3,570,587 rows" "SELECT count() = 3570587 FROM $(t peers)"
assert_query "torrent_snapshots: 14,557,461 rows" "SELECT count() = 14557461 FROM $(t torrent_snapshots)"
assert_query "peer_snapshots: 123,916,260 rows" "SELECT count() = 123916260 FROM $(t peer_snapshots)"

assert_unique bittorrent_user_activity_torrents id
assert_unique bittorrent_user_activity_peers id
assert_unique bittorrent_user_activity_torrent_snapshots id
assert_unique bittorrent_user_activity_peer_snapshots id

# The ids join with nothing left over, as in the source.
assert_query "every torrent snapshot names a known torrent and tracker" "
    SELECT countIf(torrent_id NOT IN (SELECT id FROM $(t torrents))) = 0
       AND countIf(tracker_id NOT IN (SELECT id FROM $(t trackers))) = 0
    FROM $(t torrent_snapshots)"
assert_query "every peer snapshot names a known peer and torrent snapshot" "
    SELECT countIf(peer_id NOT IN (SELECT id FROM $(t peers))) = 0
       AND countIf(torrent_snapshot_id NOT IN (SELECT id FROM $(t torrent_snapshots))) = 0
    FROM $(t peer_snapshots)"
assert_query "14,885 torrents have snapshots" "SELECT uniqExact(torrent_id) = 14885 FROM $(t torrent_snapshots)"

# A timestamp that failed to parse would be at the epoch; the crawl ran 2008-10-24 .. 2008-12-09.
assert_query "peer snapshot times are inside the crawl" "
    SELECT min(created) >= '2008-10-28' AND max(created) < '2008-12-10' FROM $(t peer_snapshots)"
assert_query "peer dates are inside the crawl" "
    SELECT min(created) >= '2008-10-24' AND max(last_seen) < '2008-12-10' FROM $(t peers)"
# The scrapes the tracker did not answer: None in the source.
assert_query "num_complete is NULL on 28,179 snapshots and num_incomplete on 24,314" "
    SELECT countIf(num_complete IS NULL) = 28179 AND countIf(num_incomplete IS NULL) = 24314
    FROM $(t torrent_snapshots)"
assert_query "progress is a fraction" "SELECT min(progress) >= 0 AND max(progress) <= 1 FROM $(t peer_snapshots)"

monitor_finish
