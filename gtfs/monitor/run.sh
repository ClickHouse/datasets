#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh gtfs_vehicle_positions timestamp '10 MINUTE'
assert_query "at least 100 vehicles seen in the last hour" "SELECT uniq(vehicle_id) >= 100 FROM \`$DB\`.gtfs_vehicle_positions WHERE timestamp >= now() - INTERVAL 1 HOUR"
monitor_finish
