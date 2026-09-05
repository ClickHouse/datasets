#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows isd 3500000000
assert_min_rows isd_stations 20000
assert_query "covers 1901-2025" "SELECT toYear(min(timestamp)) <= 1901 AND toYear(max(timestamp)) = 2025 FROM \`$DB\`.isd"
monitor_finish
