#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows tw_weather 130000000
# The bulk of the distribution, not its extremes. 508 of 76,563,079 readings fall outside
# -30..50 after the -99.x missing-data codes are nulled out - a -39.4 that 381 rows share and
# looks like another sentinel, and a scatter of one-offs up to 224.8. A century of paper
# records transcribed by hand has those in it, and an assertion on min and max is an assertion
# about the worst single row rather than about the data. The percentile band is what moves if
# a column shifts or a unit changes.
assert_query "temperatures are plausible" "
    SELECT quantile(0.0001)(Tx) > -20 AND quantile(0.9999)(Tx) < 45
       AND countIf(Tx < -30 OR Tx > 50) / count() < 0.0001
    FROM \`$DB\`.tw_weather WHERE Tx IS NOT NULL"
# The whole span, which is the point of the archive: it begins in 1896, and reading the date as
# a DateTime - which starts in 1970 - silently put the first 74 years of it on the epoch.
assert_query "covers 1896 to 2023" "
    SELECT toYear(min(MeasuredDate)) <= 1896 AND toYear(max(MeasuredDate)) >= 2023
    FROM \`$DB\`.tw_weather"
monitor_finish
