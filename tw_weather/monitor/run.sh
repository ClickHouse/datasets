#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows tw_weather 130000000
assert_query "temperatures are plausible" "SELECT min(Tx) > -30 AND max(Tx) < 50 FROM \`$DB\`.tw_weather WHERE Tx IS NOT NULL"
assert_query "covers 1896-2023" "SELECT toYear(min(MeasuredDate)) <= 1900 AND toYear(max(MeasuredDate)) >= 2023 FROM \`$DB\`.tw_weather"
monitor_finish
