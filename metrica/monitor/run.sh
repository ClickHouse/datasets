#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "metrica_hits has exactly 8873898 rows" "SELECT count() = 8873898 FROM \`$DB\`.metrica_hits"
assert_query "metrica_visits has exactly 1680609 rows" "SELECT count() = 1680609 FROM \`$DB\`.metrica_visits"
assert_query "metrica_hits_100m has 100 M rows" "SELECT count() = 100000000 FROM \`$DB\`.metrica_hits_100m"
monitor_finish
