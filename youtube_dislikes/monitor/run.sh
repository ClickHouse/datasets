#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows youtube 4500000000
assert_query "ClickHouse channel is present" "SELECT count() > 50 FROM \`$DB\`.youtube WHERE uploader = 'ClickHouse'"
monitor_finish
