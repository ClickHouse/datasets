#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows uk_price_paid 28000000
assert_query "latest transaction within 90 days" "SELECT max(date) >= today() - 90 FROM \`$DB\`.uk_price_paid"
assert_query "starts in 1995" "SELECT min(date) < '1995-02-01' FROM \`$DB\`.uk_price_paid"
monitor_finish
