#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows nypd_complaints 8000000
assert_query "reports are at most 120 days old" "SELECT max(date_reported) >= today() - 120 FROM \`$DB\`.nypd_complaints"
assert_query "all five boroughs present" "SELECT uniqExactIf(borough, borough != '') >= 5 FROM \`$DB\`.nypd_complaints"
monitor_finish
