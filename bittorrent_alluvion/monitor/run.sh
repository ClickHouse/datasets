#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen 2003 trace (image sizes checked at download), so every count is exact.
t() { echo "\`$DB\`.bittorrent_alluvion_$1"; }
assert_query "listings: 1,103,192 rows" "SELECT count() = 1103192 FROM $(t listings)"
assert_query "sessions: 10,540,156 rows" "SELECT count() = 10540156 FROM $(t sessions)"
assert_query "pages: 24,370 rows" "SELECT count() = 24370 FROM $(t pages)"
assert_query "2,248 snapshots, 2003-10-23 12:39:51 .. 2003-12-10 11:30:01" "
    SELECT uniqExact(snapshot) = 2248 AND min(snapshot) = '2003-10-23 12:39:51' AND max(snapshot) = '2003-12-10 11:30:01'
    FROM $(t pages)"
assert_query "417,166 sessions over 2,429 torrents" "
    SELECT uniqExact(info_hash, peer_id) = 417166 AND uniqExact(info_hash) = 2429 FROM $(t sessions)"

# The page accounting agrees with the tables.
assert_query "listing rows match the pages' count" "
    SELECT (SELECT sum(count) FROM $(t pages) WHERE kind = 'listing_rows') = (SELECT count() FROM $(t listings))"
assert_query "session rows match the pages' count" "
    SELECT (SELECT sum(count) FROM $(t pages) WHERE kind = 'session_rows') = (SELECT count() FROM $(t sessions))"
assert_query "two pages were malformed and skipped" "
    SELECT sum(count) = 2 FROM $(t pages) WHERE kind LIKE '%_malformed'"
assert_query "one listing per torrent per snapshot" "
    SELECT count() = uniqExact(tracker, snapshot, info_hash) FROM $(t listings)"

# Peer pages were saved on the hour only, so only those snapshots have ipids.
assert_query "no ipid on a half-hour snapshot" "
    SELECT countIf(ipid IS NOT NULL AND toMinute(snapshot) = 30) = 0 FROM $(t sessions)"
assert_query "ipid on 5,084,230 readings" "SELECT countIf(ipid IS NOT NULL) = 5084230 FROM $(t sessions)"
# A date that failed to parse would be at the epoch.
assert_query "registration dates are in September - December 2003" "
    SELECT min(uploaded) >= '2003-09-01' AND max(uploaded) < '2003-12-11' FROM $(t listings)"
assert_query "178 negative connection times, all around the trackers' clock changes" "
    SELECT countIf(connected < 0) = 178
       AND countIf(connected < 0 AND NOT (snapshot BETWEEN '2003-10-26' AND '2003-11-04')) = 0
    FROM $(t sessions)"

monitor_finish
