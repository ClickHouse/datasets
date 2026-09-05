#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ghcnh 5000000000
assert_query "observations at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.ghcnh"
assert_query "temperatures are plausible" "SELECT max(temperature) < 60 AND min(temperature) > -95 FROM \`$DB\`.ghcnh WHERE timestamp >= now() - INTERVAL 30 DAY"
monitor_finish
