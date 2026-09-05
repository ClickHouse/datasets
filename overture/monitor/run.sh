#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows overture_buildings 2000000000
assert_query "the loaded release is at most 60 days old" "SELECT parseDateTimeBestEffort(left('$(state_get release 1970-01-01)', 10)) >= today() - 60"
assert_query "samples are consistent (10% +- 1%)" "SELECT abs((SELECT count() FROM \`$DB\`.overture_buildings_sample10) / (SELECT count() FROM \`$DB\`.overture_buildings) - 0.1) < 0.01"
monitor_finish
