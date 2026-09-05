#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows cell_towers 43000000
assert_query "coordinates are valid" "SELECT countIf(abs(lat) > 90 OR abs(lon) > 180) = 0 FROM \`$DB\`.cell_towers"
assert_query "all radio types present" "SELECT uniqExact(radio) >= 5 FROM \`$DB\`.cell_towers"
monitor_finish
