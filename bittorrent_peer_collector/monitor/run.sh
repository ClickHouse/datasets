#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen 2016 measurement (zip size checked at download), so every count is exact.
T="\`$DB\`.bittorrent_peer_collector_replies"
assert_query "450,067 replies" "SELECT count() = 450067 FROM $T"
assert_query "five sources with their line counts" "
    SELECT groupArray((source, c)) = [('mgtracker.org', 90028), ('router.bittorrent.com', 90094),
        ('tracker.baravik.org', 90069), ('tracker.opentrackr.org', 89816), ('tracker1.wasabii.com.tw', 90060)]
    FROM (SELECT toString(source) AS source, count() AS c FROM $T GROUP BY source ORDER BY source)"
assert_query "92,103,523 peer entries, 232,205 distinct peers" "
    SELECT sum(length(peers)) = 92103523 AND uniqExactArray(peers) = 232205 FROM $T"
assert_query "tracker replies carry counts that add up, DHT replies none" "
    SELECT countIf(NOT is_dht AND (total IS NULL OR total != seeders + leechers)) = 0
       AND countIf(is_dht AND (seeders IS NOT NULL OR total IS NOT NULL)) = 0
       AND countIf(is_dht != (source = 'router.bittorrent.com')) = 0
    FROM $T"
assert_query "tracker replies hold at most 50 peers" "SELECT max(length(peers)) <= 50 FROM $T WHERE NOT is_dht"
# A time that did not convert would be at the epoch; the run was 2016-05-09 08:05 .. 05-10 09:08 UTC.
assert_query "every reply is inside the run" "
    SELECT min(time) >= '2016-05-09 08:05:49' AND max(time) < '2016-05-10 09:09:00' FROM $T"

monitor_finish
