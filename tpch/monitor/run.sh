#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "nation has 25 rows" "SELECT count() = 25 FROM \`$DB\`.tpch_nation"
assert_query "region has 5 rows" "SELECT count() = 5 FROM \`$DB\`.tpch_region"
assert_min_rows tpch_lineitem 599000000
assert_min_rows tpch_orders 150000000
assert_query "orders and lineitem agree" "SELECT (SELECT uniqExact(l_orderkey) FROM \`$DB\`.tpch_lineitem) = (SELECT count() FROM \`$DB\`.tpch_orders)"
monitor_finish
