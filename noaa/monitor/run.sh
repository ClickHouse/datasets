#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows noaa 1000000000
assert_min_rows noaa_stations 100000
assert_min_rows noaa_ski_resorts 364
assert_query "data is at most 5 days old" "SELECT max(date) >= today() - 5 FROM \`$DB\`.noaa"
# 1763, not 1900. csv/by_year/ goes back to 1750, and after that there is nothing until 1763 -
# the early files are a handful of European stations and a few tens of thousands of rows each.
# From 1763 the series is unbroken, so that is what is checked, plus the fact that the
# pre-1763 outlier is still there.
assert_query "every year since 1763 is present" \
    "SELECT uniqExact(toYear(date)) = toYear(today()) - 1762
     FROM \`$DB\`.noaa WHERE date >= '1763-01-01'"
assert_query "and 1750, which is the oldest year the source has" \
    "SELECT min(toYear(date)) = 1750 FROM \`$DB\`.noaa"
assert_query "temperatures are plausible" "SELECT max(tempMax) < 600 AND min(tempMin) > -950 FROM \`$DB\`.noaa"
monitor_finish
