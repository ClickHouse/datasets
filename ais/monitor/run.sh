#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ais_positions 1000000000
assert_query "data is at most 6 months old" "SELECT max(timestamp) >= now() - INTERVAL 6 MONTH FROM \`$DB\`.ais_positions"
assert_query "at least 10 k vessels in the last loaded month" "SELECT uniq(mmsi) >= 10000 FROM \`$DB\`.ais_positions WHERE timestamp >= (SELECT max(timestamp) - INTERVAL 30 DAY FROM \`$DB\`.ais_positions)"
monitor_finish
