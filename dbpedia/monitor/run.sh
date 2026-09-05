#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "exactly 1 M articles" "SELECT count() = 1000000 FROM \`$DB\`.dbpedia"
assert_query "all vectors have 1536 dimensions" "SELECT countIf(length(vector) != 1536) = 0 FROM \`$DB\`.dbpedia"
monitor_finish
