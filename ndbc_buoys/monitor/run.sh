#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ndbc_observations 100000000
assert_min_rows ndbc_stations 1000
assert_fresh ndbc_observations time '400 DAY'
assert_query "observations start in the 1970s" "SELECT min(time) < '1985-01-01' FROM \`$DB\`.ndbc_observations"
assert_query "sentinels were turned into nulls, not kept as readings" "
    SELECT count() = 0 FROM \`$DB\`.ndbc_observations
    WHERE wind_dir = 999 OR air_temp = 999 OR water_temp = 999 OR pressure = 9999"
assert_query "temperatures are plausible" "
    SELECT countIf(air_temp < -60 OR air_temp > 60) / countIf(air_temp IS NOT NULL) < 0.0001
    FROM \`$DB\`.ndbc_observations"
monitor_finish
