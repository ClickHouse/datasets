#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows noaa 1000000000
assert_min_rows noaa_stations 100000
assert_query "data is at most 5 days old" "SELECT max(date) >= today() - 5 FROM \`$DB\`.noaa"
assert_query "every year since 1900 is present" "SELECT uniqExact(toYear(date)) = toYear(today()) - 1899 FROM \`$DB\`.noaa"
assert_query "temperatures are plausible" "SELECT max(tempMax) < 600 AND min(tempMin) > -950 FROM \`$DB\`.noaa"
monitor_finish
