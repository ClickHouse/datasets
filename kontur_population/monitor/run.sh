#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows kontur_population 30000000
assert_query "world population is about 8 billion" "SELECT sum(population) BETWEEN 7000000000 AND 9000000000 FROM \`$DB\`.kontur_population"
monitor_finish
