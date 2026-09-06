#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows photos 200000000
assert_query "every photo has a square thumbnail" "SELECT countIf(url_sq = '') / count() < 0.01 FROM \`$DB\`.photos"
assert_query "coordinates are inside the Mercator range" "
    SELECT count() = 0 FROM \`$DB\`.photos WHERE lat <= -85.0511 OR lat >= 85.0511 OR lon < -180 OR lon > 180"
assert_query "the dates are plausible" "
    SELECT countIf(datetaken >= '2000-01-01' AND datetaken < now()) / count() > 0.9 FROM \`$DB\`.photos"
monitor_finish
