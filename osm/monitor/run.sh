#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows osm_nodes 10000000000
assert_min_rows osm_nodes_history 9000000000
assert_min_rows osm_ways 1200000000
assert_min_rows osm_relations 15000000
assert_min_rows osm_road_edges 1000000000
assert_query "samples are consistent (10% +- 1%)" "SELECT abs((SELECT count() FROM \`$DB\`.osm_nodes_sample10) / (SELECT count() FROM \`$DB\`.osm_nodes) - 0.1) < 0.01"

# The gap check, and the reason the ledger keys on a sequence number. OSM numbers its daily diffs
# consecutively, so the sequences applied must be a run without holes: if the count of them is not
# max - min + 1, one was skipped, and a skipped diff is a day of edits that will never arrive.
assert_query "no replication diff was skipped" "SELECT count() = 0 OR count() = max(sequence) - min(sequence) + 1 FROM \`$DB\`.osm_replication FINAL"
# Freshness follows from the above: the newest applied diff should be yesterday's or today's.
# Failing this means the updater has stopped running, not that it ran badly.
assert_query "the newest diff applied is recent" "SELECT count() = 0 OR max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.osm_replication FINAL"
assert_query "nodes are at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.osm_nodes"
# The ways keep up with the same diffs as the nodes, and the road graph is rebuilt weekly.
assert_query "ways are at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.osm_ways"
assert_query "relations are at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.osm_relations"
# A segment joins two consecutive nodes of a way, so very few can be long. Some genuinely are: on
# 2026-12-21 the longest of 15 over 100 km was the 366 km Mirny-Vostok traverse in Antarctica,
# and the rest were highway=proposed roads drawn with a handful of points. A pairing bug - bridging
# a missing node, or pairing points of different ways - would make thousands, and some absurd.
assert_query "road segments are not implausibly long" "SELECT countIf(length_m > 100000) < 1000 AND max(length_m) < 1000000 FROM \`$DB\`.osm_road_edges"
monitor_finish
