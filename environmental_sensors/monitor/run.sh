#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows sensors 20000000000
assert_query "data is at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.sensors"
assert_query "recent days have > 10 M rows" "SELECT min(c) > 10000000 FROM (SELECT date, count() AS c FROM \`$DB\`.sensors WHERE date >= today() - 8 AND date < today() - 2 GROUP BY date)"
monitor_finish
