#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows birds 1000000000
assert_min_rows birds_sample10 100000000
assert_min_rows birds_vernacular_names 100000
assert_fresh birds date '90 DAY'
assert_query "everything is a bird" "SELECT count() = 0 FROM \`$DB\`.birds WHERE family = ''"
assert_query "most observations have a common name" "
    SELECT countIf(vernacularname != '') / count() > 0.9 FROM \`$DB\`.birds"
assert_query "coordinates are inside the Mercator range" "
    SELECT count() = 0 FROM \`$DB\`.birds WHERE lat <= -85.0511 OR lat >= 85.0511 OR lon < -180 OR lon > 180"
monitor_finish
