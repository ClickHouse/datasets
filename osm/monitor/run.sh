#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows osm_nodes 10000000000
assert_min_rows osm_nodes_history 9000000000
assert_query "nodes are at most 21 days old" "SELECT max(timestamp) >= now() - INTERVAL 21 DAY FROM \`$DB\`.osm_nodes"
assert_query "samples are consistent (10% +- 1%)" "SELECT abs((SELECT count() FROM \`$DB\`.osm_nodes_sample10) / (SELECT count() FROM \`$DB\`.osm_nodes) - 0.1) < 0.01"
monitor_finish
