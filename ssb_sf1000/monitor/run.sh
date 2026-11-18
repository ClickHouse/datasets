#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ssb_sf1000_lineorder 5993989011
assert_min_rows ssb_sf1000_customer 29970000
assert_min_rows ssb_sf1000_part 1998000
assert_min_rows ssb_sf1000_supplier 1998000
# The date dimension is seven years of days and is the same at every scale factor.
assert_query "date dimension has 7 years" "SELECT count() = 2556 FROM \`$DB\`.ssb_sf1000_date"
# The flat table is the fact table with its dimensions joined in, so an inner join that lost
# rows - a key that does not resolve - shows up here and nowhere else.
assert_query "flat table has the same row count as lineorder" "
    SELECT (SELECT count() FROM \`$DB\`.ssb_sf1000_lineorder) = (SELECT count() FROM \`$DB\`.ssb_sf1000_lineorder_flat)"
assert_query "orders span the benchmark's seven years" "
    SELECT min(LO_ORDERDATE) < toDate('1992-02-01') AND max(LO_ORDERDATE) > toDate('1998-01-01')
    FROM \`$DB\`.ssb_sf1000_lineorder"
monitor_finish
