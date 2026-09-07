#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows sfpd_incidents 2000000
assert_fresh sfpd_incidents time '7 DAY'
assert_query "both halves are present" "SELECT uniqExact(era) = 2 FROM \`$DB\`.sfpd_incidents"
assert_query "the halves meet without a gap in 2018" "
    SELECT count() > 0 FROM \`$DB\`.sfpd_incidents WHERE time BETWEEN '2018-05-01' AND '2018-07-01'"
assert_query "coordinates are in San Francisco or absent" "
    SELECT countIf(lat != 0 AND (lat < 37.6 OR lat > 37.9 OR lon < -123.2 OR lon > -122.3)) / count() < 0.01
    FROM \`$DB\`.sfpd_incidents"
monitor_finish
