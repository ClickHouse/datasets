#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ssb_lineorder 599000000
assert_query "flat table has the same row count as lineorder" "SELECT (SELECT count() FROM \`$DB\`.ssb_lineorder) = (SELECT count() FROM \`$DB\`.ssb_lineorder_flat)"
assert_query "date dimension has 7 years" "SELECT count() = 2556 FROM \`$DB\`.ssb_date"
assert_min_rows ssb_customer 3000000
assert_min_rows ssb_part 1400000
assert_min_rows ssb_supplier 200000
monitor_finish
