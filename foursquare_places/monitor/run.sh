#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows foursquare_places 100000000
assert_min_rows foursquare_categories 1000
assert_query "the loaded release is at most 90 days old" "SELECT toDate('$(state_get release 1970-01-01)') >= today() - 90"
monitor_finish
