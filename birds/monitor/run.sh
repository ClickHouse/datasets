#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows birds 1000000000
assert_min_rows birds_sample10 100000000
assert_min_rows birds_vernacular_names 100000
# The GBIF snapshot is monthly; the eBird Observation Dataset inside it is not. EOD is an
# annual release, so the snapshot of 2026-11-01 - the one loaded - carries observations that
# stop on 2025-12-31. A 90-day freshness check measured the wrong clock and went red every
# spring; what it should assert is that the data reaches the end of the last complete year.
assert_query "observations reach the end of the last complete year" "
    SELECT max(date) >= toDate(concat(toString(toYear(today()) - 1), '-12-01')) FROM \`$DB\`.birds"
assert_query "everything is a bird" "SELECT count() = 0 FROM \`$DB\`.birds WHERE family = ''"
assert_query "most observations have a common name" "
    SELECT countIf(vernacularname != '') / count() > 0.9 FROM \`$DB\`.birds"
assert_query "coordinates are inside the Mercator range" "
    SELECT count() = 0 FROM \`$DB\`.birds WHERE lat <= -85.0511 OR lat >= 85.0511 OR lon < -180 OR lon > 180"
monitor_finish
