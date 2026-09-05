#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ontime 200000000
assert_query "data is at most 5 months old" "SELECT max(FlightDate) >= today() - INTERVAL 5 MONTH FROM \`$DB\`.ontime"
assert_query "every month since 1987-10 is present" "SELECT uniqExact(toYYYYMM(FlightDate)) = dateDiff('month', toDate('1987-10-01'), max(FlightDate)) + 1 FROM \`$DB\`.ontime"
monitor_finish
