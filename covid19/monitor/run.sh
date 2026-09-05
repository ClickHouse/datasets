#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows covid19 12000000
assert_query "covers 2020-01 .. 2022-09" "SELECT min(date) <= '2020-01-05' AND max(date) >= '2022-09-01' FROM \`$DB\`.covid19"
assert_query "cumulative confirmed is non-decreasing for US" "SELECT max(d) >= 0 FROM (SELECT cumulative_confirmed - lagInFrame(cumulative_confirmed) OVER (ORDER BY date) AS d FROM \`$DB\`.covid19 WHERE location_key = 'US')"
monitor_finish
