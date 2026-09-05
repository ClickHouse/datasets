#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows tpcds_sf1_store_sales 2851599
assert_min_rows tpcds_sf1_catalog_sales 1427132
assert_min_rows tpcds_sf1_web_sales 712190
assert_min_rows tpcds_sf1_inventory 11627550
assert_query "date_dim covers 73049 days" "SELECT count() = 73049 FROM \`$DB\`.tpcds_sf1_date_dim"
for t in call_center catalog_page catalog_returns customer customer_address customer_demographics household_demographics income_band item promotion reason ship_mode store store_returns time_dim warehouse web_page web_returns web_site; do
    assert_min_rows "tpcds_$t" 1
done
monitor_finish
