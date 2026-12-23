#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows sensors 20000000000
assert_query "data is at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.sensors"
assert_query "recent days have > 10 M rows" "SELECT min(c) > 10000000 FROM (SELECT date, count() AS c FROM \`$DB\`.sensors WHERE date >= today() - 8 AND date < today() - 2 GROUP BY date)"
# The cloud copy of this history stored sensor_id as UInt16 and wrapped every id above 65535;
# 12.8% of June 2022 belongs to such sensors. None at all there means the wrapped copy got in.
assert_query "June 2022 has sensor ids above 65535" "SELECT countIf(sensor_id > 65535) > 10000000 FROM \`$DB\`.sensors WHERE timestamp >= '2022-06-01 00:00:00' AND timestamp < '2022-07-01 00:00:00'"
assert_query "no month since October 2015 is missing" "SELECT count() = dateDiff('month', toDate('2015-10-01'), toStartOfMonth(today() - 3)) + 1 FROM (SELECT DISTINCT toStartOfMonth(date) FROM \`$DB\`.sensors)"
monitor_finish
