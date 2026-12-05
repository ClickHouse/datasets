#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen 2007 crawl (tarball sizes checked at download), so every count is exact.
t() { echo "\`$DB\`.pplive_$1"; }
assert_query "snapshots: 1,748,140 rows" "SELECT count() = 1748140 FROM $(t snapshots)"
assert_query "partners: 542,691 rows" "SELECT count() = 542691 FROM $(t partners)"
assert_query "997 crawls per channel by 7 crawlers over 24 hours" "
    SELECT groupArray(c) = [997, 997] AND max(k) = 7 AND min(h) = 24
    FROM (SELECT channel, uniqExact(hour, minute, crawler) AS c, uniqExact(crawler) AS k, uniqExact(hour) AS h
          FROM $(t snapshots) GROUP BY channel ORDER BY channel)"
assert_query "40,077 and 45,985 distinct peers in channels 1 and 2" "
    SELECT groupArray(p) = [40077, 45985]
    FROM (SELECT channel, uniqExact(peer) AS p FROM $(t snapshots) GROUP BY channel ORDER BY channel)"
assert_query "one row per peer per crawl" "SELECT count() = uniqExact(channel, hour, minute, crawler, peer) FROM $(t snapshots)"
assert_query "11,624,654 partner entries, never an empty answer" "
    SELECT sum(length(partners)) = 11624654 AND countIf(empty(partners)) = 0 FROM $(t partners)"
assert_query "10,553 probed peers answered" "SELECT uniqExact(channel, peer) = 10553 FROM $(t partners)"
assert_query "hours and minutes are a clock" "
    SELECT max(hour) <= 23 AND max(minute) <= 59 FROM (SELECT hour, minute FROM $(t snapshots) UNION ALL SELECT hour, minute FROM $(t partners))"

monitor_finish
