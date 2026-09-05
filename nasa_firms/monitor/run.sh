#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows firms 100000000
assert_query "detections at most 45 days old" "SELECT max(acq_date) >= today() - 45 FROM \`$DB\`.firms"
assert_query "at least 80 countries" "SELECT uniqExact(country) >= 80 FROM \`$DB\`.firms"
monitor_finish
