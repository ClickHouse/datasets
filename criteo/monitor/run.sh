#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "all 24 days are loaded" "SELECT uniqExact(date) = 24 FROM \`$DB\`.criteo"
assert_min_rows criteo 4000000000
assert_query "click-through rate is plausible (2..5%)" "SELECT avg(clicked) BETWEEN 0.02 AND 0.05 FROM \`$DB\`.criteo"
monitor_finish
