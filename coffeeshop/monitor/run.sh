#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows coffeeshop_dim_locations 1000
assert_min_rows coffeeshop_dim_products 26
assert_min_rows coffeeshop_fact_sales_500m 721000000
assert_query "every sale refers to a known location" "
    SELECT count() = 0 FROM \`$DB\`.coffeeshop_fact_sales_500m
    WHERE location_id NOT IN (SELECT location_id FROM \`$DB\`.coffeeshop_dim_locations)"
assert_query "sales are dated between 2020 and now" "
    SELECT min(order_date) >= '2020-01-01' AND max(order_date) <= today() FROM \`$DB\`.coffeeshop_fact_sales_500m"
monitor_finish
