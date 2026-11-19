#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "nation has 25 rows" "SELECT count() = 25 FROM \`$DB\`.tpch_sf1000_nation"
assert_query "region has 5 rows" "SELECT count() = 5 FROM \`$DB\`.tpch_sf1000_region"
assert_min_rows tpch_sf1000_lineitem 5940000000
assert_min_rows tpch_sf1000_orders 1485000000
# Scale 1000 is the first where order keys pass 2^32 - they are allocated sparsely up to
# 6,000,000,000 for 1,500,000,000 orders. A UInt32 column takes them silently (DuckDB writes
# Parquet int64, ClickHouse narrows on insert) and the only trace is impossible values, so
# assert the range rather than trusting the type.
assert_query "order keys are not truncated" "SELECT min(o_orderkey) = 1 AND max(o_orderkey) = 6000000000 FROM \`$DB\`.tpch_sf1000_orders"
assert_query "orders and lineitem agree" "SELECT (SELECT uniqExact(l_orderkey) FROM \`$DB\`.tpch_sf1000_lineitem) = (SELECT count() FROM \`$DB\`.tpch_sf1000_orders)"
monitor_finish
