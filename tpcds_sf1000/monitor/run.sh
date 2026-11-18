#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows tpcds_sf1000_store_sales 2850000000
assert_min_rows tpcds_sf1000_catalog_sales 1425000000
assert_min_rows tpcds_sf1000_web_sales 712000000
assert_min_rows tpcds_sf1000_inventory 783000000
assert_query "date_dim covers 73049 days" "SELECT count() = 73049 FROM \`$DB\`.tpcds_sf1000_date_dim"
for t in call_center catalog_page catalog_returns customer customer_address customer_demographics household_demographics income_band item promotion reason ship_mode store store_returns time_dim warehouse web_page web_returns web_site; do
    # "${DATASET}_$t", not "tpcds_$t": the tables carry the scale factor in their names, one
    # set per scale, and all three scales share this loop. The wrong spelling asked for
    # tpcds_store and reported all nineteen dimensions missing.
    assert_min_rows "${DATASET}_$t" 1
done
monitor_finish
