#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "nation has 25 rows" "SELECT count() = 25 FROM \`$DB\`.tpch_sf1000_nation"
assert_query "region has 5 rows" "SELECT count() = 5 FROM \`$DB\`.tpch_sf1000_region"
assert_min_rows tpch_sf1000_lineitem 5940000000
assert_min_rows tpch_sf1000_orders 1485000000
assert_query "orders and lineitem agree" "SELECT (SELECT uniqExact(l_orderkey) FROM \`$DB\`.tpch_sf1000_lineitem) = (SELECT count() FROM \`$DB\`.tpch_sf1000_orders)"
monitor_finish
