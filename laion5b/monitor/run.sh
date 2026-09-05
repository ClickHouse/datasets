#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "100 M rows" "SELECT count() = 100000000 FROM \`$DB\`.laion_5b_100m"
assert_query "vectors have 768 dimensions" "SELECT length(vector) = 768 FROM \`$DB\`.laion_5b_100m LIMIT 1"
monitor_finish
